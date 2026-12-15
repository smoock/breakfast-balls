import { PRESENCE_MS, REACTION_COOLDOWN_MS, ROOM_TTL_SECONDS, RoomError } from './rooms.mjs';

const liveKey = (code, hash) => `bb:live:${code}:${hash}`;

// One short-lived key per seat. Read the group's activity and merge only the
// authenticated caller's changes atomically. Never rewrite the room on a poll.
const ACTIVITY = `local live = redis.call('MGET', unpack(KEYS))
local seat = tonumber(ARGV[1])
local update = cjson.decode(ARGV[2])
local previous = live[seat] and cjson.decode(live[seat]) or {}
if not previous.at or previous.at <= update.at then
  if not update.away and not update.prep then update.prep = previous.prep end
  if not update.reaction or (previous.reaction and previous.reaction.round == update.reaction.round
      and update.at - previous.reaction.at < tonumber(ARGV[3])) then
    update.reaction = previous.reaction
  end
  live[seat] = cjson.encode(update)
  redis.call('SET', KEYS[seat], live[seat], 'PX', ARGV[4])
end
return live`;

const CAS = `local raw = redis.call('GET', KEYS[1])
if not raw then return 0 end
local room = cjson.decode(raw)
if room.revision ~= tonumber(ARGV[1]) then return 0 end
for i = 2, #KEYS do
  local rawLive = redis.call('GET', KEYS[i])
  if rawLive then
    local live = cjson.decode(rawLive)
    if not live.away and live.at > tonumber(ARGV[4]) then return 0 end
  end
end
if ARGV[2] == 'null' then redis.call('DEL', KEYS[1])
else redis.call('SET', KEYS[1], ARGV[2], 'EX', ARGV[3]) end
return 1`;
const RATE = `local count = redis.call('INCR', KEYS[1])
if count == 1 then redis.call('EXPIRE', KEYS[1], ARGV[1]) end
return count`;

export class RedisRoomStore {
  constructor({ url, token, fetchImpl = fetch } = {}) {
    if (!url || !token) throw new RoomError(503, 'online_unavailable', 'Online play is not configured yet. Local play is available.');
    const endpoint = new URL(url);
    if (endpoint.protocol !== 'https:') throw new RoomError(503, 'online_unavailable', 'Online storage requires HTTPS.');
    this.url = endpoint.toString();
    this.token = token;
    this.fetch = fetchImpl;
  }
  async command(command) {
    try {
      const response = await this.fetch(this.url, { method: 'POST',
        headers: { Authorization: `Bearer ${this.token}`, 'Content-Type': 'application/json' },
        body: JSON.stringify(command), signal: AbortSignal.timeout(8000) });
      if (!response.ok) throw new Error('Storage request failed');
      const result = await response.json();
      if (result.error) throw new Error('Storage command failed');
      return result.result;
    } catch {
      throw new RoomError(503, 'storage_unavailable', 'Online storage is temporarily unavailable. Retry in a moment.');
    }
  }
  async get(code) {
    const raw = await this.command(['GET', `bb:room:${code}`]);
    return raw ? JSON.parse(raw) : null;
  }
  async create(room) {
    return await this.command(['SET', `bb:room:${room.code}`, JSON.stringify(room), 'EX', ROOM_TTL_SECONDS, 'NX']) === 'OK';
  }
  async activity(room, seat, update) {
    const keys = room.seats.map(s => liveKey(room.code, s.tokenHash));
    const live = await this.command(update
      ? ['EVAL', ACTIVITY, keys.length, ...keys, seat + 1, JSON.stringify(update), REACTION_COOLDOWN_MS, PRESENCE_MS]
      : ['MGET', ...keys]);
    const result = new Map();
    live.forEach((value, i) => { if (value) result.set(room.seats[i].tokenHash, JSON.parse(value)); });
    return result;
  }
  async compareAndSet(code, revision, room, absent = [], now = Date.now()) {
    const keys = [`bb:room:${code}`, ...absent.map(hash => liveKey(code, hash))];
    const command = ['EVAL', CAS, keys.length, ...keys, revision, JSON.stringify(room), ROOM_TTL_SECONDS];
    if (absent.length) command.push(now - PRESENCE_MS);
    return await this.command(command) === 1;
  }
  async rateLimit(key, limit, seconds) {
    return await this.command(['EVAL', RATE, 1, `bb:rate:${key}`, seconds]) <= limit;
  }
}

export function productionStore(env = process.env) {
  return new RedisRoomStore({ url: env.KV_REST_API_URL || env.UPSTASH_REDIS_REST_URL,
    token: env.KV_REST_API_TOKEN || env.UPSTASH_REDIS_REST_TOKEN });
}
