import catalog from '../game/courses.json' with { type: 'json' };

// Stable IDs keep private rooms and historical records independent of menu order.
// Augusta National keeps the original ID for clients, rooms and record books
// created when the course was named Magnolia Pines.
export const defaultCourseId = 'magnolia';
const byId = new Map(catalog.map(course => [course.id, course]));
export const courseFor = (id = defaultCourseId) => byId.get(id);
