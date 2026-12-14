import test from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { LeaderboardService, roomRecordEvents } from '../server/leaderboard.mjs';
import { MemoryLeaderboardStore, RedisLeaderboardStore } from '../server/leaderboard-store.mjs';
import { RoomService } from '../server/rooms.mjs';
const event = (overrides = {}) => ({ id: randomBytes(16).toString('hex'), kind: 'longest_drive', value: 280, name: 'JO', tees: 0, ...overrides });
const post = (service, events) => service.handle({ op: 'submit', events });

test('independent clients share best records, tee books, ties, and permanent storage', async () => {
  const store = new MemoryLeaderboardStore();
  const a = new LeaderboardService(store), b = new LeaderboardService(store);
  await Promise.all([post(a, [event({ value: 300 })]), post(b, [event({ value: 350, name: 'SAM' })])]);
  await post(a, [event({ value: 250, tees: 1 }), event({ kind: 'front_nine', value: 34 }), event({ kind: 'front_nine', value: 40, name: 'BAD' })]);
  await post(b, [event({ value: 350, name: 'TIE' })]);
  const { boards } = await new LeaderboardService(store).handle({ op: 'read' });
  assert.equal(boards.championship.longest_drive.value, 350);
  assert.equal(boards.championship.longest_drive.name, 'SAM');
  assert.equal(boards.club.longest_drive.value, 250);
  assert.equal(boards.championship.front_nine.value, 34);
});
test('retry after a lost response counts each ace once and rejects event ID reuse atomically', async () => {
  const service = new LeaderboardService(new MemoryLeaderboardStore());
  const ace = event({ kind: 'hole_in_ones', value: 1, name: 'A' });
  await Promise.all([post(service, [ace]), post(service, [ace])]);
  const other = event({ kind: 'hole_in_ones', value: 1, name: 'SAM' });
  await assert.rejects(post(service, [other, { ...ace, name: 'B' }]), e => e.status === 409);
  const { boards } = await service.handle({ op: 'read' });
  assert.equal(boards.championship.hole_in_ones.value, 1);
  assert.equal(boards.championship.hole_in_ones.name, 'A');
});
test('reject malformed records and rate-limit writes', async () => {
  const service = new LeaderboardService(new MemoryLeaderboardStore());
  for (const bad of [{ name: '' }, { name: 'TOOLONG' }, { name: '<svg>' }, { value: Infinity }, { value: 701 }, { tees: 2 }, { kind: '__proto__' }, { kind: 'front_nine', value: 8 }, { kind: 'hole_in_ones', value: 2 }]) {
    await assert.rejects(post(service, [event(bad)]), e => e.status === 400);
  }
  for (let i = 0; i < 51; i++) await post(service, [event()]);
  await assert.rejects(post(service, [event()]), e => e.status === 429);
});
function roomFixture() {
  const p = (name, scores=[]) => ({ tag: name, scores, strokes: 1, done: true, breakfast_used: false });
  const room = { code: 'ABCDEF', revision: 1, config: { mode: 0, tees: 0, holes: 18, nine: 0 },
    seats: [{ name: 'JO', tokenHash: 'unique-host' }, { name: 'SAM', tokenHash: 'unique-guest' }],
    snapshot: { player_index: 0, players: [p('JO'), p('SAM')], club: 0, record_lie: 'FAIRWAY', shot_distance: 300, hole_index: 0 } };
  return { room, next: structuredClone(room) };
}
test('online results publish only after keeping a shot; no breakfast/challenge or unrelated-hole scores', () => {
  const { room, next } = roomFixture();
  assert.equal(roomRecordEvents(room, next, 'settle').length, 0);
  assert.equal(roomRecordEvents(room, next, 'breakfast').length, 0);
  assert.deepEqual(roomRecordEvents(room, next, 'advance').map(e => e.kind), ['hole_in_ones', 'longest_drive']);
  room.snapshot.players[0].breakfast_used = true;
  assert.equal(roomRecordEvents(room, next, 'advance').length, 0);
  room.config.mode = 2;
  assert.equal(roomRecordEvents(room, next, 'advance').length, 0);
});
test('online 9/18-hole records use each player and course side; partial and breakfast rounds excluded', () => {
  const { room, next } = roomFixture();
  room.snapshot.players.forEach(p => { p.strokes=4; p.done=true; p.scores=Array(17).fill(4); });
  next.snapshot.players.forEach(p => { p.scores=Array(18).fill(4); });
  next.snapshot.players[1].breakfast_used=true;
  const records = roomRecordEvents(room, next, 'advance');
  assert.deepEqual(records.map(e => [e.name,e.kind,e.value]), [['JO','front_nine',36],['JO','back_nine',36],['JO','course_total',72]]);
  room.config.holes=9; room.config.nine=1;
  room.snapshot.players[0].scores=Array(8).fill(4); next.snapshot.players[0].scores=Array(9).fill(4);
  assert.deepEqual(roomRecordEvents(room,next,'advance').map(e=>e.kind), ['back_nine']);
});
test('room outbox survives server storage failure; poll/retry drains without counting twice', async () => {
  const store = new MemoryLeaderboardStore();
  const records = new LeaderboardService(store);
  const room = { code:'ABCDEF', revision:0, recordEvents:[event({kind:'hole_in_ones',value:1})] };
  await store.create(room);
  const service = new RoomService(store, { records });
  const submit = store.submitRecords.bind(store);
  store.submitRecords = async () => { throw Error('temporary outage'); };
  await service.flushRecords(room);
  assert.equal((await store.get(room.code)).recordEvents.length,1);
  store.submitRecords=submit;
  await Promise.all([service.flushRecords(room),service.flushRecords(room)]);
  assert.equal((await store.get(room.code)).recordEvents.length,0);
  assert.equal((await records.handle({op:'read'})).boards.championship.hole_in_ones.value,1);
});
// Optional integration check uses isolated Redis keys and deletes only those keys.
test('Redis executes atomic Lua writes, deduplication, and persistence', { skip: !process.env.LEADERBOARD_TEST_REDIS_URL }, async () => {
  const namespace = `bb:test:records:${randomBytes(12).toString('hex')}`;
  class IsolatedStore extends RedisLeaderboardStore {
    async command(command) {
      return super.command(command.map(v => typeof v === 'string' && v.startsWith('bb:records:') ? namespace + ':' + v : v));
    }
  }
  const store = new IsolatedStore({ url: process.env.LEADERBOARD_TEST_REDIS_URL, token: process.env.LEADERBOARD_TEST_REDIS_TOKEN });
  const service = new LeaderboardService(store);
  try {
    const ace=event({kind:'hole_in_ones',value:1});
    await Promise.all([post(service,[ace,event({value:310})]),post(service,[ace,event({value:320})])]);
    const {boards}=await service.handle({op:'read'});
    assert.equal(boards.championship.hole_in_ones.value,1);
    assert.equal(boards.championship.longest_drive.value,320);
    await assert.rejects(post(service,[{...ace,name:'Z'}]),e=>e.status===409);
  } finally {
    await store.command(['DEL','bb:records:v1','bb:records:receipts:v1','bb:records:aces:v1']);
  }
});
