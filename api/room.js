import { RoomService } from '../server/rooms.mjs';
import { productionLeaderboardStore } from '../server/leaderboard-store.mjs';
import { LeaderboardService } from '../server/leaderboard.mjs';
import { roomHTTP } from '../server/http.mjs';
let service;
export default roomHTTP(() => {
  if (!service) {
    const store = productionLeaderboardStore();
    service = new RoomService(store, { records: new LeaderboardService(store) });
  }
  return service;
}, { trustProxy: true });
