"""READ-01: short read scopes pin and reuse one verified event projection."""
from __future__ import annotations

import pytest

from carlos_sim import DomainEvent, SQLiteEventStore
from carlos_sim.store import IntegrityError,InvalidEvent


def test_read_scope_reuses_verified_state_is_read_only_and_expires(tmp_path):
    with SQLiteEventStore(tmp_path / "read-scope.sqlite") as store:
        store.create_world("test")
        statements: list[str] = []
        store.db.set_trace_callback(statements.append)
        try:
            with store.read_consistent("test") as state:
                after_entry = len(statements)
                assert store.load("test") is state
                assert store.verify("test") is state
                assert len(statements) == after_entry
                with pytest.raises(InvalidEvent, match="writes are forbidden"):
                    store.append("test", "forbidden", 0,
                                 [DomainEvent("LocationCreated", None, "test", 0,
                                              {"id": "site", "name": "Site"})],
                                 bootstrap=True)
                with pytest.raises(InvalidEvent, match="snapshots are forbidden"):
                    store.snapshot("test")
                assert store.load("test").revision == 0
        finally:
            store.db.set_trace_callback(None)

        saved = store.append(
            "test", "after-read", 0,
            [DomainEvent("LocationCreated", None, "test", 0,
                         {"id": "site", "name": "Site"})],
            bootstrap=True,
        )
        assert saved.revision == 1
        assert store.load("test").revision == 1
        assert store.verify("test").to_dict() == saved.to_dict()


def test_latest_ui_scope_pins_checkpoint_replays_tail_and_keeps_audit_separate(tmp_path):
    with SQLiteEventStore(tmp_path / "latest-read.sqlite") as store:
        store.create_world("test")
        first=store.append("test","first",0,[DomainEvent(
            "LocationCreated",None,"test",0,{"id":"one","name":"One"})],bootstrap=True)
        store.snapshot("test")
        second=store.append("test","second",first.revision,[DomainEvent(
            "LocationCreated",None,"test",0,{"id":"two","name":"Two"})],bootstrap=True)
        with pytest.MonkeyPatch.context() as patch:
            patch.setattr(store,"verify",lambda *_:pytest.fail("UI frame replayed genesis"))
            with store.read_latest("test") as state:
                assert state.revision==second.revision
                assert store.load("test") is state
                with pytest.raises(InvalidEvent,match="writes are forbidden"):
                    store.append("test","blocked",state.revision,[DomainEvent(
                        "LocationCreated",None,"test",0,{"id":"three","name":"Three"})],bootstrap=True)
        assert store.verify("test").to_dict()==second.to_dict()


def test_latest_ui_scope_still_rejects_corrupt_checkpoint_and_replayed_tail(tmp_path):
    with SQLiteEventStore(tmp_path / "bad-checkpoint.sqlite") as store:
        store.create_world("test")
        first=store.append("test","first",0,[DomainEvent(
            "LocationCreated",None,"test",0,{"id":"one","name":"One"})],bootstrap=True)
        store.snapshot("test")
        store.db.execute("UPDATE snapshots SET hash=? WHERE world_id=?",
                         ("0"*64,"test"))
        with pytest.raises(IntegrityError,match="hash mismatch"):
            with store.read_latest("test"):
                pass

    with SQLiteEventStore(tmp_path / "bad-tail.sqlite") as store:
        store.create_world("test")
        first=store.append("test","first",0,[DomainEvent(
            "LocationCreated",None,"test",0,{"id":"one","name":"One"})],bootstrap=True)
        store.snapshot("test")
        store.append("test","second",first.revision,[DomainEvent(
            "LocationCreated",None,"test",0,{"id":"two","name":"Two"})],bootstrap=True)
        store.db.execute("UPDATE events SET hash=? WHERE world_id=? AND seq=2",
                         ("0"*64,"test"))
        with pytest.raises(IntegrityError,match="event hash mismatch"):
            with store.read_latest("test"):
                pass
