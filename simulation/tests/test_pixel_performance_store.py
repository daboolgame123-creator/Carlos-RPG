"""Immutable decode reuse and atomic derived checkpoints never replace replay."""
import json
import sqlite3
from unittest.mock import patch

import pytest

from carlos_sim import DomainEvent, SQLiteEventStore,canonical_hash
from carlos_sim.store import IntegrityError, InvalidEvent


def event(ident):
    return DomainEvent('LocationCreated',None,'checkpoint equivalence',0,{'id':ident,'name':ident})


def seed(db):
    db.create_world('test')
    return db.append('test','market',0,[event('market')],checkpoint=True)


def test_checkpoint_is_identical_to_old_append_then_snapshot_and_reopens(tmp_path):
    paths=[tmp_path/'old.db',tmp_path/'new.db']
    with SQLiteEventStore(paths[0]) as old, SQLiteEventStore(paths[1]) as new:
        for db in (old,new):db.create_world('test')
        for i,who in enumerate(('salma','basim','nora','adel','huda')):
            old.append('test',who,i,[event(who)]);old.snapshot('test')
            new.append('test',who,i,[event(who)],checkpoint=True)
        assert old.verify('test').to_dict()==new.verify('test').to_dict()
        for table in ('worlds','commands','events','snapshots'):
            assert old.db.execute('SELECT * FROM '+table).fetchall()==new.db.execute('SELECT * FROM '+table).fetchall()
    with SQLiteEventStore(paths[1]) as db:
        assert db.verify('test').revision==5


def test_decode_reuse_is_immutable_detached_and_bounded(tmp_path):
    with SQLiteEventStore(tmp_path/'cache.db') as db:
        state=seed(db)
        for i in range(12):
            state=db.append('test','more'+str(i),state.revision,[event('place'+str(i))],checkpoint=True)
            loaded=db.load('test')
            with pytest.raises(TypeError):loaded.locations['market']['name']='changed'
            copy=loaded.to_dict();copy['locations']['market']['name']='changed'
            assert db.load('test').locations['market']['name']=='market'
            assert len(db._decoded_states)<=4
        assert db.verify('test').to_dict()==state.to_dict()


@pytest.mark.parametrize('table,column',[('worlds','initial_state'),('snapshots','state')])
@pytest.mark.parametrize('external',[False,True])
def test_warm_cache_does_not_hide_changed_sqlite_payload(tmp_path,table,column,external):
    path=tmp_path/'changed.db'
    with SQLiteEventStore(path) as db:
        seed(db);db.load('test');db.verify('test')
        writer=sqlite3.connect(path,isolation_level=None) if external else db.db
        try:writer.execute('UPDATE '+table+' SET '+column+'=?',('{"tampered":true}',))
        finally:
            if external:writer.close()
        with pytest.raises(IntegrityError):db.load('test')
        with pytest.raises(IntegrityError):db.verify('test')


def test_replay_still_checks_old_event_hash_under_a_warm_snapshot(tmp_path):
    with SQLiteEventStore(tmp_path/'events.db') as db:
        seed(db);db.load('test')
        raw=json.loads(db.db.execute('SELECT payload FROM events').fetchone()[0])
        raw['data']['name']='unrecorded name'
        db.db.execute('UPDATE events SET payload=?',(json.dumps(raw),))
        for check in (lambda:db.verify('test'),lambda:db.load('test',use_snapshot=False)):
            with pytest.raises(IntegrityError):check()


def test_rehashed_forged_snapshot_still_fails_full_replay(tmp_path):
    with SQLiteEventStore(tmp_path/'forged.db') as db:
        state=seed(db);db.load('test')
        forged=state.to_dict();forged['locations']['market']['name']='forged'
        db.db.execute('UPDATE snapshots SET state=?,hash=?',(json.dumps(forged),canonical_hash(forged)))
        with pytest.raises(IntegrityError):db.verify('test')


def test_checkpoint_failure_rolls_back_events_commands_and_head(tmp_path):
    with SQLiteEventStore(tmp_path/'atomic.db') as db:
        before=seed(db).to_dict()
        with patch.object(db,'_write_snapshot',side_effect=sqlite3.OperationalError('disk failure')):
            with pytest.raises(sqlite3.OperationalError):db.append('test','fail',1,[event('other')],checkpoint=True)
        assert not db.db.in_transaction
        assert db.verify('test').to_dict()==before
        assert db.db.execute('SELECT count(*) FROM commands WHERE command_id=?',('fail',)).fetchone()[0]==0
        assert db.db.execute('SELECT count(*) FROM events').fetchone()[0]==1


def test_retiring_previous_checkpoint_is_atomic_and_failure_keeps_both_history_and_snapshot(tmp_path):
    with SQLiteEventStore(tmp_path/'replace.db') as db:
        before=seed(db).to_dict()
        db.db.execute("CREATE TRIGGER fail_prune BEFORE DELETE ON snapshots BEGIN SELECT RAISE(ABORT, 'prune failed'); END")
        with pytest.raises(sqlite3.IntegrityError):
            db.append('test','replace',1,[event('other')],checkpoint=True,previous_checkpoint=1)
        assert db.verify('test').to_dict()==before
        assert db.db.execute('SELECT revision FROM snapshots').fetchall()==[(1,)]
        db.db.execute('DROP TRIGGER fail_prune')
        statements=[];db.db.set_trace_callback(statements.append)
        state=db.append('test','replace',1,[event('other')],checkpoint=True,previous_checkpoint=1)
        db.db.set_trace_callback(None)
        assert sum(s=='COMMIT' for s in statements)==1
        assert db.db.execute('SELECT revision FROM snapshots').fetchall()==[(2,)]
        assert db.db.execute('SELECT count(*) FROM events').fetchone()[0]==2
        assert db.verify('test').to_dict()==state.to_dict()


def test_rollback_does_not_reuse_an_uncommitted_head_and_duplicate_is_pure(tmp_path):
    with SQLiteEventStore(tmp_path/'rollback.db') as db:
        before=seed(db).to_dict();db.load('test')
        db.db.execute('BEGIN IMMEDIATE')
        db.db.execute('DELETE FROM snapshots')
        assert db.load('test').to_dict()==before
        db.db.execute('ROLLBACK')
        assert db.load('test').to_dict()==before
        changes=db.db.total_changes
        assert db.append('test','market',0,[event('market')],checkpoint=True).to_dict()==before
        assert db.db.total_changes==changes
        with db.read_consistent('test'):
            with pytest.raises(InvalidEvent):db.append('test','write',1,[event('blocked')],checkpoint=True)
        for value in (1,0,'yes',None):
            with pytest.raises(ValueError):db.append('test','bad',1,[event('bad')],checkpoint=value)
