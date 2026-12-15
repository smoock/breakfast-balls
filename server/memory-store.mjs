import { PRESENCE_MS, REACTION_COOLDOWN_MS, ROOM_TTL_SECONDS } from './rooms.mjs';

// Used only by the explicitly launched localhost development server and tests.
// Production never imports this module or silently falls back to process memory.
export class MemoryRoomStore {
  constructor({ now = Date.now } = {}) { this.rooms = new Map(); this.limits = new Map(); this.now = now; }
  async get(code) {
    const entry = this.rooms.get(code);
    if (!entry || entry.expires <= this.now()) { this.rooms.delete(code); return null; }
    return structuredClone(entry.room);
  }
  async create(room) {
    const old = this.rooms.get(room.code);
    if (old && old.expires > this.now()) return false;
    this.rooms.set(room.code, { room: structuredClone(room), live: new Map(), expires: this.now() + ROOM_TTL_SECONDS * 1000 });
    return true;
  }
  async activity(room, seat, update) {
    const live = this.rooms.get(room.code)?.live;
    if (!live) return new Map();
    for (const [key, value] of live) {
      if (this.now() - value.at >= PRESENCE_MS) live.delete(key);
    }
    if (update) {
      const key = room.seats[seat].tokenHash;
      const previous = live.get(key);
      if (!previous || previous.at <= update.at) {
        const next = { ...previous, ...update };
        if (update.away) delete next.prep;
        if (update.reaction && previous?.reaction?.round === update.reaction.round
            && update.at - previous.reaction.at < REACTION_COOLDOWN_MS) next.reaction = previous.reaction;
        live.set(key, next);
      }
    }
    return structuredClone(live);
  }
  async compareAndSet(code, revision, room, absent = [], now = this.now()) {
    const old = this.rooms.get(code);
    if (!old || old.expires <= this.now() || old.room.revision !== revision) return false;
    for (const key of absent) {
      const player = old.live.get(key);
      if (player && !player.away && now - player.at < PRESENCE_MS) return false;
    }
    if (!room) this.rooms.delete(code);
    else {
      const live = new Map(old.live);
      for (const key of live.keys()) if (!room.seats.some(s => s.tokenHash === key)) live.delete(key);
      this.rooms.set(code, { room: structuredClone(room), live, expires: this.now() + ROOM_TTL_SECONDS * 1000 });
    }
    return true;
  }
  async rateLimit(key, limit, seconds) {
    let entry = this.limits.get(key);
    if (!entry || entry.expires <= this.now()) {
      entry = { count: 0, expires: this.now() + seconds * 1000 };
      this.limits.set(key, entry);
    }
    return ++entry.count <= limit;
  }
}
