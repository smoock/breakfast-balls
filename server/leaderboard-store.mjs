import { emptyBoards } from './leaderboard.mjs';
import { RedisRoomStore } from './redis-store.mjs';
import { MemoryRoomStore } from './memory-store.mjs';
import { RoomError } from './rooms.mjs';
import { defaultCourseId } from './courses.mjs';

// Augusta keeps the original database keys. Other courses get their own
// boards and per-name counts. Receipt IDs remain unique across all courses.
const suffix = courseId => courseId === defaultCourseId ? '' : ':' + courseId;

// The record update and event receipt are one Redis transaction. Records have
// no expiry; room expiry and redeploys cannot erase the shared record book.
export const RECORDS_LUA = `
local events = cjson.decode(ARGV[1])
local boards = cjson.decode(redis.call('GET', KEYS[1]) or ARGV[2])
local batch = {}
for _, e in ipairs(events) do
  local prior = redis.call('HGET', KEYS[2], e.id) or batch[e.id]
  if prior and prior ~= e.fingerprint then return false end
  batch[e.id] = e.fingerprint
end
for _, e in ipairs(events) do
  if redis.call('HSETNX', KEYS[2], e.id, e.fingerprint) == 1 then
    local book = boards[e.tees == 0 and 'championship' or 'club']
    local old = book[e.kind]
    if e.kind == 'hole_in_ones' then
      local count = redis.call('HINCRBY', KEYS[3], tostring(e.tees) .. ':' .. e.name, 1)
      book[e.kind] = {value=old.value + 1, name=e.name, detail=e.name .. ' · ' .. count .. ' career ace' .. (count == 1 and '' or 's')}
    elseif (e.kind == 'longest_drive' and e.value > old.value) or (e.kind ~= 'longest_drive' and e.value < old.value) then
      local detail = e.kind == 'longest_drive' and (math.floor(e.value + 0.5) .. ' yd drive') or (string.gsub(e.kind, '_', ' ') .. ' · ' .. e.value)
      book[e.kind] = {value=e.value, name=e.name, detail=detail}
    end
  end
end
local result = cjson.encode(boards)
redis.call('SET', KEYS[1], result)
return result`;
export class RedisLeaderboardStore extends RedisRoomStore {
  async readRecords(courseId = defaultCourseId) {
    const raw = await this.command(['GET', 'bb:records:v1' + suffix(courseId)]);
    return raw ? JSON.parse(raw) : emptyBoards();
  }
  async submitRecords(events, courseId = defaultCourseId) {
    const key = suffix(courseId);
    const result = await this.command(['EVAL', RECORDS_LUA, 3, 'bb:records:v1' + key, 'bb:records:receipts:v1',
      'bb:records:aces:v1' + key, JSON.stringify(events), JSON.stringify(emptyBoards())]);
    if (!result) throw new RoomError(409, 'record_reused', 'A record identifier cannot be reused.');
    return JSON.parse(result);
  }
}
export class MemoryLeaderboardStore extends MemoryRoomStore {
  constructor(options) { super(options); this.boards = new Map(); this.receipts = new Map(); this.aces = new Map(); }
  async readRecords(courseId = defaultCourseId) { return structuredClone(this.boards.get(courseId) ?? emptyBoards()); }
  async submitRecords(events, courseId = defaultCourseId) {
    const batch = new Map(this.receipts);
    for (const e of events) {
      if (batch.has(e.id) && batch.get(e.id) !== e.fingerprint) throw new RoomError(409, 'record_reused', 'A record identifier cannot be reused.');
      batch.set(e.id, e.fingerprint);
    }
    const boards = this.boards.get(courseId) ?? emptyBoards();
    this.boards.set(courseId, boards);
    for (const e of events) {
      if (this.receipts.has(e.id)) continue;
      this.receipts.set(e.id, e.fingerprint);
      const book = boards[e.tees === 0 ? 'championship' : 'club'];
      const old = book[e.kind];
      if (e.kind === 'hole_in_ones') {
        const key = `${courseId}:${e.tees}:${e.name}`; const count = (this.aces.get(key) || 0) + 1; this.aces.set(key, count);
        book[e.kind] = { value: old.value + 1, name: e.name, detail: `${e.name} · ${count} career ace${count === 1 ? '' : 's'}` };
      } else if (e.kind === 'longest_drive' ? e.value > old.value : e.value < old.value) {
        book[e.kind] = { value: e.value, name: e.name, detail: e.kind === 'longest_drive' ? `${Math.round(e.value)} yd drive` : `${e.kind.replaceAll('_',' ')} · ${e.value}` };
      }
    }
    return this.readRecords(courseId);
  }
}
export function productionLeaderboardStore(env = process.env) {
  return new RedisLeaderboardStore({ url: env.KV_REST_API_URL || env.UPSTASH_REDIS_REST_URL, token: env.KV_REST_API_TOKEN || env.UPSTASH_REDIS_REST_TOKEN });
}
