import { RoomError } from './rooms.mjs';
import { FeedbackService,equal,fail,hash } from './feedback.mjs';
import { FeedbackAuth } from './feedback-auth.mjs';
import { FeedbackPush } from './feedback-push.mjs';

export function feedbackHTTP(storeFactory,{env=process.env,trustProxy=false}={}) {
  return async (req,res)=>{
    res.setHeader('Cache-Control','no-store');res.setHeader('Content-Type','application/json; charset=utf-8');res.setHeader('X-Content-Type-Options','nosniff');
    const send=(code,value)=>{res.statusCode=code;res.end(JSON.stringify(value));};
    try {
      if(req.method!=='POST'){res.setHeader('Allow','POST');fail(405,'method','Use POST.');}
      if(!/^application\/json(?:\s*;|$)/i.test(req.headers['content-type'] || ''))fail(415,'json_required','Send JSON.');
      const max=20000;let raw=req.body;
      if(raw===undefined){const chunks=[];let size=0;for await(const chunk of req){size+=chunk.length;if(size>max)fail(413,'too_large','Request too large.');chunks.push(chunk);}raw=Buffer.concat(chunks).toString();}
      if(Buffer.byteLength(typeof raw==='object' && !Buffer.isBuffer(raw) ? JSON.stringify(raw) : raw)>max)fail(413,'too_large','Request too large.');
      let body;try{body=typeof raw==='string' || Buffer.isBuffer(raw) ? JSON.parse(raw.toString()) : raw;}catch{fail(400,'invalid_json','Invalid JSON.');}
      if(!body || typeof body!=='object' || Array.isArray(body))fail(400,'invalid_json','Send a JSON object.');
      const worker=typeof body.op==='string' && body.op.startsWith('worker_');
      const publicOp=['submit','status'].includes(body.op);
      const configured=env.FEEDBACK_ORIGIN || 'https://breakfast-balls.vercel.app';
      const origin=req.headers.origin;
      // Native players may omit Origin; every browser/admin write must match the configured site.
      if(req.headers['sec-fetch-site']==='cross-site' || (origin && origin!==configured) || (!publicOp && !worker && origin!==configured))fail(403,'wrong_origin','Open the feedback inbox on its configured website.');
      if(worker && (!env.FEEDBACK_WORKER_TOKEN || !equal(req.headers.authorization,`Bearer ${env.FEEDBACK_WORKER_TOKEN}`)))fail(401,'worker_auth','Invalid worker credentials.');
      const store=storeFactory();const service=new FeedbackService(store);const auth=new FeedbackAuth(store,env);const push=new FeedbackPush(store,env);
      const ip=trustProxy ? String(req.headers['x-forwarded-for'] || req.socket?.remoteAddress || 'unknown').split(',')[0].trim() : req.socket?.remoteAddress || 'local';
      if(!await store.limit('http:'+hash(ip),180,60))fail(429,'rate_limited','Too many requests. Please wait a moment.');
      if(publicOp) {
        const result=body.op==='submit' ? await service.submit(body,ip) : await service.status(body);
        if(body.op==='submit')await push.flush(result.id).catch(()=>{});
        return send(200,result);
      }
      if(worker){
        let result;
        if(body.op==='worker_claim')result=await service.claim(body);
        else if(body.op==='worker_retry')result=await service.retry(body);
        else if(body.op==='worker_progress')result=await service.progress(body);
        else if(body.op==='worker_reconcile')result=await service.reconcile(body);
        else if(body.op==='worker_heartbeat')result=await service.workerHeartbeat(body.workerId);
        else if(body.op==='worker_notifications'){await push.flushPending();result={ok:true};}
        else fail(400,'invalid_action','Unknown worker action.');
        if(body.id)await push.flush(body.id).catch(()=>{});
        return send(200,result);
      }
      if(['session','logout','register_options','register_verify','login_options','login_verify'].includes(body.op)){
        const result=await auth.handle(body,req.headers.cookie || '',ip);
        if(result.cookie)res.setHeader('Set-Cookie',result.cookie);return send(200,result.body);
      }
      await auth.require(req.headers.cookie || '');
      if(body.op==='list')return send(200,await service.list(body.offset));
      if(body.op==='review')return send(200,await service.review(body));
      if(body.op==='push_config')return send(200,{enabled:push.enabled(),publicKey:env.FEEDBACK_VAPID_PUBLIC_KEY || ''});
      if(body.op==='push_subscribe')return send(200,await push.subscribe(body.subscription));
      if(body.op==='push_unsubscribe'){await push.remove(body.endpoint);return send(200,{ok:true});}
      if(body.op==='push_test'){
        if(!await store.limit('push_test',5,3600))fail(429,'rate_limited','Please wait before sending another test.');
        return send(200,await push.deliver({title:'Breakfast Balls · Notifications enabled',body:'New review requests will appear here.',url:'/admin/feedback',tag:'feedback-test'},body.endpoint));
      }
      fail(400,'invalid_action','Unknown feedback action.');
    } catch(error) {
      if(error instanceof RoomError){if(error.status===429)res.setHeader('Retry-After','60');send(error.status,{error:error.error,message:error.message});}
      else send(500,{error:'server_error',message:'Feedback is temporarily unavailable. Please try again.'});
    }
  };
}
