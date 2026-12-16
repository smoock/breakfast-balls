import test from 'node:test';
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { LeaderboardService, roomRecordEvents } from '../server/leaderboard.mjs';
import { MemoryLeaderboardStore, RedisLeaderboardStore } from '../server/leaderboard-store.mjs';
import { RoomService } from '../server/rooms.mjs';
import courses from '../game/courses.json' with { type: 'json' };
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
test('each course keeps both tee books and per-player ace counts, including legacy receipts for Augusta', async () => {
  const service = new LeaderboardService(new MemoryLeaderboardStore());
  const legacy = event({ kind: 'hole_in_ones', value: 1 });
  await post(service, [legacy]);
  for (const [index, { id }] of courses.entries()) {
    const ace = index === 0 ? legacy : event({ kind: 'hole_in_ones', value: 1 });
    const first = { ...ace, course_id: id };
    const club = event({ kind: 'course_total', value: 70 + index, tees: 1, course_id: id });
    const result = await service.handle({ op: 'submit_course', course_id: id, events: [first, club] });
    assert.equal(result.course_id, id);
    assert.equal(result.boards.championship.hole_in_ones.detail, 'JO · 1 career ace');
  }
  for (const [index, { id }] of courses.entries()) {
    const { boards } = await service.handle({ op: 'read', course_id: id });
    assert.equal(boards.club.course_total.value, 70 + index);
    assert.equal(boards.championship.course_total.value, 999);
    assert.equal(boards.championship.hole_in_ones.value, 1);
    assert.equal(boards.club.hole_in_ones.value, 0);
  }
  await assert.rejects(service.handle({ op: 'submit_course', course_id: 'sawgrass', events: [legacy] }), e => e.status === 409);
  const saved = await service.handle({ op: 'read' });
  assert.equal(saved.course_id, 'magnolia');
  assert.equal(saved.boards.club.course_total.value, 70);
});

test('invalid course IDs and mixed-course batches are rejected before writing', async () => {
  const service = new LeaderboardService(new MemoryLeaderboardStore());
  for (const course_id of [null, 0, '__proto__', 'fake', ['st_andrews']]) {
    await assert.rejects(service.handle({ op: 'read', course_id }), e => e.error === 'invalid_course');
  }
  await assert.rejects(service.handle({ op: 'submit_course', events: [event()] }), e => e.error === 'invalid_course');
  const mixed = [event({ course_id: 'sawgrass' }), event({ course_id: 'pinehurst_2' })];
  await assert.rejects(service.handle({ op: 'submit_course', course_id: 'sawgrass', events: mixed }), e => e.error === 'invalid_record');
  assert.equal((await service.handle({ op: 'read', course_id: 'sawgrass' })).boards.championship.longest_drive.value, 0);
});

test('Redis keys preserve original books and isolate course boards and ace counts with shared receipt checks', async () => {
  const commands = [];
  class CaptureStore extends RedisLeaderboardStore {
    async rateLimit() { return true; }
    async command(command) {
      commands.push(command);
      return command[0] === 'GET' ? null : command.at(-1);
    }
  }
  const service = new LeaderboardService(new CaptureStore({ url: 'https://test.upstash.io', token: 'test' }));
  await post(service, [event()]);
  await service.handle({ op: 'submit_course', course_id: 'torrey_south', events: [event()] });
  await service.handle({ op: 'read', course_id: 'torrey_south' });
  assert.deepEqual(commands[0].slice(3, 6), ['bb:records:v1', 'bb:records:receipts:v1', 'bb:records:aces:v1']);
  assert.deepEqual(commands[1].slice(3, 6), ['bb:records:v1:torrey_south', 'bb:records:receipts:v1', 'bb:records:aces:v1:torrey_south']);
  assert.deepEqual(commands[2], ['GET', 'bb:records:v1:torrey_south']);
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
    for (const [i, course] of courses.slice(1).entries()) {
      const course_id = course.id;
      const events = [event({ course_id, kind: 'hole_in_ones', value: 1 }),
        event({ course_id, tees: 1, value: 275 + i })];
      const update = { op: 'submit_course', course_id, events };
      await Promise.all([service.handle(update), service.handle(update)]);
      const result = await service.handle({ op: 'read', course_id });
      assert.equal(result.boards.championship.hole_in_ones.value, 1);
      assert.equal(result.boards.championship.longest_drive.value, 0);
      assert.equal(result.boards.club.longest_drive.value, 275 + i);
      await assert.rejects(service.handle({ ...update, events: [{ ...ace, course_id }] }), e => e.status === 409);
    }
    assert.deepEqual((await service.handle({ op: 'read' })).boards, boards);
  } finally {
    const extra = courses.slice(1).flatMap(({ id }) => [`bb:records:v1:${id}`, `bb:records:aces:v1:${id}`]);
    await store.command(['DEL','bb:records:v1','bb:records:receipts:v1','bb:records:aces:v1', ...extra]);
  }
});
