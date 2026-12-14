import { LeaderboardService } from '../server/leaderboard.mjs';
import { productionLeaderboardStore } from '../server/leaderboard-store.mjs';
import { roomHTTP } from '../server/http.mjs';
let service;
export default roomHTTP(() => service ??= new LeaderboardService(productionLeaderboardStore()), { trustProxy: true });
