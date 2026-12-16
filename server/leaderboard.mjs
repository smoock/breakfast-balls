import { createHash } from 'node:crypto';
import { RoomError } from './rooms.mjs';
import { courseFor, defaultCourseId } from './courses.mjs';

export const emptyBook = () => ({
  hole_in_ones: { value: 0, name: '-----', detail: 'No aces recorded' },
  longest_drive: { value: 0, name: '-----', detail: 'No drive recorded' },
  front_nine: { value: 999, name: '-----', detail: 'No front nine recorded' },
  back_nine: { value: 999, name: '-----', detail: 'No back nine recorded' },
  course_total: { value: 999, name: '-----', detail: 'No full round recorded' },
});
export const emptyBoards = () => ({ championship: emptyBook(), club: emptyBook() });
const hash = value => createHash('sha256').update(value).digest('hex');
export function validateEvent(event, courseId = event?.course_id ?? defaultCourseId) {
  const limits = { longest_drive: [1, 700], front_nine: [9, 81], back_nine: [9, 81], course_total: [18, 162], hole_in_ones: [1, 1] };
  if (!event || typeof event !== 'object' || !Object.hasOwn(limits, event.kind)
      || !courseFor(courseId) || (event.course_id !== undefined && event.course_id !== courseId)
      || !/^[a-f0-9]{32,64}$/.test(event.id) || typeof event.id !== 'string'
      || ![0, 1].includes(event.tees) || typeof event.name !== 'string' || !/^[A-Z]{1,5}$/.test(event.name)
      || typeof event.value !== 'number' || !Number.isFinite(event.value)
      || event.value < limits[event.kind][0] || event.value > limits[event.kind][1]
      || (event.kind !== 'longest_drive' && !Number.isInteger(event.value))) {
    throw new RoomError(400, 'invalid_record', 'Invalid leaderboard record.');
  }
  const clean = { id: event.id, tees: event.tees, kind: event.kind, name: event.name, value: event.value };
  // Preserve original receipt hashes so a pre-update retry stays idempotent.
  if (courseId !== defaultCourseId) clean.course_id = courseId;
  return { ...clean, fingerprint: hash(JSON.stringify(clean)) };
}
export class LeaderboardService {
  constructor(store) { this.store = store; }
  async submitEvents(events, courseId = events[0]?.course_id ?? defaultCourseId) {
    const valid = events.map(event => validateEvent(event, courseId));
    return this.store.submitRecords(valid, courseId);
  }
  async handle(request, ip = 'unknown') {
    // New clients use a distinct write operation for additional courses. A
    // legacy API must reject these updates instead of crediting Augusta.
    const op = request?.op === 'submit_course' ? 'submit' : request?.op;
    if (!['read', 'submit'].includes(op)) throw new RoomError(400, 'invalid_operation', 'Unknown leaderboard action.');
    const limit = op === 'read' ? 120 : 60;
    if (!await this.store.rateLimit(`records:${op}:${hash(ip).slice(0,24)}`, limit, 60)) {
      throw new RoomError(429, 'rate_limited', 'Leaderboard is busy. Please retry in a moment.');
    }
    const course = courseFor(request.course_id);
    if (!course || (request.op === 'submit_course' && !request.course_id)) throw new RoomError(400, 'invalid_course', 'Choose a valid course.');
    if (op === 'submit') {
      if (!Array.isArray(request.events) || !request.events.length || request.events.length > 16) throw new RoomError(400, 'invalid_record', 'Send 1–16 records.');
      return { course_id: course.id, boards: await this.submitEvents(request.events, course.id) };
    }
    return { course_id: course.id, boards: await this.store.readRecords(course.id) };
  }
}

// Derive records from accepted online transitions, never spectator simulations.
// Keep an outbox in the room checkpoint so retries/reconnects finish delivery.
export function roomRecordEvents(room, next, op) {
  if (op !== 'advance' || room.config.mode === 2) return [];
  const current = room.snapshot;
  const events = [];
  const add = (seat, kind, value, suffix) => events.push({
    id: hash(`${room.seats[seat].tokenHash}:${kind}:${suffix}`),
    course_id: room.config.course_id ?? defaultCourseId,
    tees: room.config.tees, name: room.seats[seat].name, kind, value,
  });
  const seat = current.player_index;
  const player = current.players[seat];
  if (!player.breakfast_used && player.strokes === 1) {
    if (player.done) add(seat, 'hole_in_ones', 1, current.hole_index);
    if (current.club === 0 && ['FAIRWAY', 'FIRST CUT'].includes(current.record_lie)
        && current.shot_distance > 0 && current.shot_distance <= 700) {
      add(seat, 'longest_drive', current.shot_distance, current.hole_index);
    }
  }
  for (let i = 0; i < next.snapshot.players.length; i++) {
    const p = next.snapshot.players[i];
    if (p.breakfast_used || p.scores.length <= current.players[i].scores.length) continue;
    const scores = p.scores;
    const sum = values => values.reduce((a,b) => a+b, 0);
    if (scores.length >= 9 && (room.config.holes === 18 || (room.config.holes === 9 && room.config.nine === 0))) add(i, 'front_nine', sum(scores.slice(0,9)), 'round');
    if (scores.length === 9 && room.config.holes === 9 && room.config.nine === 1) add(i, 'back_nine', sum(scores), 'round');
    if (scores.length === 18 && room.config.holes === 18) {
      add(i, 'back_nine', sum(scores.slice(9)), 'round');
      add(i, 'course_total', sum(scores), 'round');
    }
  }
  return events;
}
