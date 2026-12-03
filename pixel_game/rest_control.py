"""Session clock policy around the player's durable authoritative rest."""
from carlos_sim.player_needs import player_rest_signal, REST_SECONDS


class RestControl:
    def __init__(self, session, world, player):
        self.session, self.world, self.player = session, world, player
        self.previous = None

    def start(self, command_id, seconds=REST_SECONDS):
        s = self.session
        s.gateway.rest(command_id=command_id, expected_revision=s.store.load(self.world).revision, seconds=seconds)
        self.previous = (s.paused, s.speed)
        s.paused, s.speed = False, 3600
        s.credit = 0

    def restore(self):
        if self.previous is not None:
            self.session.paused, self.session.speed = self.previous
            self.previous = None
            self.session.credit = 0

    def finish_if_due(self, state):
        if self.previous is not None and player_rest_signal(state, self.player) is None:
            self.restore()
            self.session.notice = 'اكتملت الاستراحة؛ عادت سرعة الزمن السابقة.'

    def cancel(self, command_id):
        s = self.session
        s.gateway.cancel_rest(command_id=command_id, expected_revision=s.store.load(self.world).revision)
        self.restore()
        s.notice = 'أُلغيت الاستراحة دون تعافٍ مبكر؛ عادت سرعة الزمن السابقة.'

    def view(self, state):
        signal = player_rest_signal(state, self.player)
        if signal is None:
            return None
        _, schedule, data = signal
        return {'start': data['started_at'], 'due': schedule['due'],
                'remaining_seconds': max(0, schedule['due'] - state.time),
                'duration_seconds': schedule['due'] - data['started_at'],
                'previous_speed': self.previous[1] if self.previous else None}
