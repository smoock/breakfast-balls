import { feedbackStore } from '../server/feedback-store.mjs';
import { feedbackHTTP } from '../server/feedback-http.mjs';
let store;
export default feedbackHTTP(()=>store ||= feedbackStore(),{trustProxy:true});
