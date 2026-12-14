import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';
import { RoomError } from './rooms.mjs';

export const hash=value=>createHash('sha256').update(String(value)).digest('hex');
export const token=()=>randomBytes(32).toString('base64url');
export const fail=(status,code,message)=>{throw new RoomError(status,code,message);};
export const equal=(a,b)=>typeof a==='string' && typeof b==='string' && timingSafeEqual(Buffer.from(hash(a),'hex'),Buffer.from(hash(b),'hex'));
export function text(value,max=4000,min=0) {
  if (typeof value!=='string' || value.trim().length<min || value.length>max) fail(400,'invalid_text',`Enter between ${min} and ${max} characters.`);
  return value.trim();
}
const ID=/^[a-f0-9]{32}$/;
const SECRET=/^[A-Za-z0-9_-]{43}$/;
const states=['needs_review','approved','implementing','testing','ready_to_release','deploying','shipped','needs_attention','declined'];
export function publicItem(item) {
  const {receiptHash,lease,...value}=item;
  return value;
}
function context(value={}) {
  if (!value || typeof value!=='object' || Array.isArray(value)) fail(400,'invalid_context','Invalid game context.');
  const result={};
  for (const key of ['build','platform','state','mode','hole','club','shot_style','input_style','tees','practice','online']) {
    if (value[key]!==undefined) result[key]=text(String(value[key]),120);
  }
  if (Array.isArray(value.ball) && value.ball.length===3 && value.ball.every(v=>Number.isFinite(v) && Math.abs(v)<100000)) result.ball=value.ball;
  return result;
}
export class FeedbackService {
  constructor(store,{now=Date.now}={}) {this.store=store;this.now=now;}
  async item(id) { if (!ID.test(id || '')) fail(400,'invalid_id','Invalid feedback ID.'); const item=await this.store.read('item:'+id); if (!item) fail(404,'not_found','Feedback not found.'); return item; }
  async submit(body,ip) {
    if (!ID.test(body.id || '') || !SECRET.test(body.receipt || '')) fail(400,'invalid_id','Invalid feedback receipt.');
    if (!['bug','suggestion','other'].includes(body.kind)) fail(400,'invalid_kind','Choose a feedback category.');
    const original={kind:body.kind,title:text(body.title,120,3),description:text(body.description,4000,10),context:context(body.context)};
    const fingerprint=hash(JSON.stringify(original));
    const existing=await this.store.read('item:'+body.id);
    if (existing) {
      if (!equal(existing.receiptHash,hash(body.receipt)) || existing.fingerprint!==fingerprint) fail(409,'duplicate_id','This feedback ID was already used.');
      return {id:existing.id,status:existing.status};
    }
    if (!await this.store.limit('submit:'+hash(ip),6,3600) || !await this.store.limit('global',200,86400)) fail(429,'rate_limited','Feedback is busy. Your report can be retried later.');
    const item={id:body.id,revision:0,status:'needs_review',original,fingerprint,receiptHash:hash(body.receipt),createdAt:this.now(),updatedAt:this.now(),
      brief:original.description,checks:'Verify the requested outcome in a repeatable player journey.\nRun the existing gameplay and browser regression checks.',
      releaseMode:'automatic',approval:null,attempts:0,events:[{at:this.now(),type:'submitted',actor:'player'}],
      notification:{version:1,sentVersion:0,attempts:0,nextAt:0}};
    if (!await this.store.save('item:'+item.id,-1,item)) return this.submit(body,ip);
    return {id:item.id,status:item.status};
  }
  async status(body) {
    const item=await this.item(body.id);
    if (!SECRET.test(body.receipt || '') || !equal(item.receiptHash,hash(body.receipt))) fail(404,'not_found','Feedback not found.');
    return {id:item.id,status:item.status,updatedAt:item.updatedAt,release:item.release?.version || null,note:item.playerNote || ''};
  }
  async list(offset=0) {
    offset=Number(offset); if (!Number.isInteger(offset) || offset<0 || offset>100000) fail(400,'invalid_page','Invalid page.');
    const ids=await this.store.ids(offset,50);
    const items=(await Promise.all(ids.map(id=>this.store.read('item:'+id)))).filter(Boolean);
    return {items:items.map(publicItem),nextOffset:ids.length===50 ? offset+50 : null,worker:await this.store.read('worker')};
  }
  async update(id,revision,mutate) {
    const current=await this.item(id);
    if (!Number.isInteger(revision) || revision!==current.revision) fail(409,'stale_revision','This item changed. Refresh it before deciding.');
    const next=structuredClone(current); mutate(next);
    next.revision++;next.updatedAt=this.now();
    if (!await this.store.save('item:'+id,current.revision,next)) fail(409,'stale_revision','This item changed. Refresh it before deciding.');
    return next;
  }
  async review(body) {
    const item=await this.update(body.id,body.revision,item=>{
      if (!['needs_review','needs_attention','approved','ready_to_release'].includes(item.status)) fail(409,'already_running','This item is already running or closed.');
      const action=body.action;
      if (action==='release') {
        if (item.status!=='ready_to_release' || !item.candidate?.commit) fail(409,'not_ready','No tested release is ready.');
        item.releaseApprovedCommit=item.candidate.commit;item.status='approved';
      } else if (action==='decline') {
        item.status='declined';item.playerNote=text(body.note || '',500);
      } else if (action==='accept') {
        item.brief=text(body.brief,6000,10);item.checks=text(body.checks,3000,10);
        if (!['automatic','playtest'].includes(body.releaseMode)) fail(400,'invalid_release_mode','Choose a release mode.');
        item.releaseMode=body.releaseMode;
        item.approval={version:(item.approval?.version || 0)+1,at:this.now(),brief:item.brief,checks:item.checks,releaseMode:item.releaseMode};
        item.approval.hash=hash(JSON.stringify(item.approval));item.status='approved';item.attempts=0;
        delete item.candidate;delete item.releaseApprovedCommit;delete item.lease;
        delete item.retryCount;
      } else fail(400,'invalid_action','Choose accept, decline, or release.');
      item.events.push({at:this.now(),type:action,actor:'owner',approvalVersion:item.approval?.version || null});
    });
    return {item:publicItem(item)};
  }
  async workerHeartbeat(workerId) {
    text(workerId,100,3);
    for (let attempt=0;attempt<5;attempt++) {
      const previous=await this.store.read('worker');
      const next={revision:(previous?.revision ?? -1)+1,id:workerId,lastSeen:this.now()};
      if (await this.store.save('worker',previous?.revision ?? -1,next)) return next;
    }
    fail(409,'busy','Worker heartbeat conflicted.');
  }
  async retry(body) {
    const current=await this.item(body.id);
    if(current.status!=='needs_attention' || !current.approval || current.lease || current.candidate || current.release || current.releaseApprovedCommit)
      fail(409,'retry_unsafe','Only an approved request that stopped before a release candidate can be retried.');
    const item=await this.update(current.id,current.revision,next=>{
      next.status='approved';next.retryCount=(next.retryCount || 0)+1;delete next.error;
      next.events.push({at:this.now(),type:'retry',actor:'worker',approvalVersion:next.approval.version});
    });
    return {id:item.id,status:item.status,approvalVersion:item.approval.version};
  }
  async claim(body) {
    await this.workerHeartbeat(body.workerId);
    const ids=[...await this.store.pending('active',this.now()),...await this.store.pending('approved',this.now())];
    if(!ids.length)return {job:null};
    // Global lease makes the initial system sequential across all workers.
    let lock=await this.store.read('lock');
    if (lock && lock.until>this.now()) return {job:null};
    const lease=token();const nextLock={revision:(lock?.revision ?? -1)+1,lease,until:this.now()+180000};
    if (!await this.store.save('lock',lock?.revision ?? -1,nextLock)) return {job:null};
    let claimed=false;
    try {
      // Sorted queues avoid reading the full feedback history on every poll.
      for (const id of ids) {
        let item=await this.item(id);
        if (['implementing','testing','deploying'].includes(item.status) && item.lease?.until<=this.now()) {
          await this.update(id,item.revision,next=>{
            next.status='needs_attention';next.error='Worker stopped before completion. Inspect the saved run and deployment before retrying.';
            next.events.push({at:this.now(),type:'lease_expired',actor:'system'});this.notify(next);
          });continue;
        }
        if (item.status!=='approved' || !item.approval) continue;
        item=await this.update(id,item.revision,next=>{
          next.status='implementing';next.attempts++;next.lease={token:lease,workerId:body.workerId,until:this.now()+180000};
          next.events.push({at:this.now(),type:'claimed',actor:'worker',approvalVersion:next.approval.version});
        });
        claimed=true;return {job:publicItem(item),lease};
      }
      return {job:null};
    } finally {if(!claimed) await this.unlock(lease);}
  }
  async unlock(lease) {
    const lock=await this.store.read('lock');
    if (lock && equal(lock.lease,lease)) await this.store.save('lock',lock.revision,{revision:lock.revision+1,until:0});
  }
  notify(item) {item.notification={...item.notification,version:(item.notification?.version || 0)+1,nextAt:0,attempts:0};}
  async progress(body) {
    const current=await this.item(body.id);
    if (!current.lease || !equal(current.lease.token,body.lease) || current.lease.until<this.now() || current.approval.hash!==body.approvalHash) fail(409,'lease_lost','The job lease or approval is no longer valid.');
    const lock=await this.store.read('lock');
    if (!lock || !equal(lock.lease,body.lease) || lock.until<this.now()) fail(409,'lease_lost','The worker lease expired.');
    if (!await this.store.save('lock',lock.revision,{...lock,revision:lock.revision+1,until:this.now()+180000})) fail(409,'lease_lost','Worker lease changed.');
    const item=await this.update(body.id,current.revision,next=>{
      next.lease.until=this.now()+180000;
      if (!body.status) return;
      const transitions={implementing:['testing','needs_attention'],testing:['ready_to_release','deploying','needs_attention'],deploying:['shipped','needs_attention']};
      if (!states.includes(body.status) || !transitions[next.status]?.includes(body.status)) fail(409,'invalid_transition','Invalid job transition.');
      if (body.status==='deploying' && next.approval.releaseMode==='playtest' && next.releaseApprovedCommit!==body.candidate?.commit) fail(409,'playtest_required','The owner must approve this exact tested commit before release.');
      if (['ready_to_release','deploying','shipped'].includes(body.status)) {
        const candidate=body.candidate;
        if (!candidate || !/^[a-f0-9]{40}$/.test(candidate.commit || '') || !candidate.testsPassed || !/^[a-f0-9]{64}$/.test(candidate.artifactHash || '')) fail(400,'missing_evidence','A tested commit and artifact hash are required.');
        next.candidate={commit:candidate.commit,artifactHash:candidate.artifactHash,testsPassed:true,summary:text(candidate.summary || '',3000),preview:text(candidate.preview || '',500)};
      }
      if (body.status==='shipped') next.release={version:next.candidate.commit.slice(0,12),at:this.now(),deployment:text(body.deployment,500,5)};
      next.status=body.status;
      if (body.error) next.error=text(body.error,2000);
      next.events.push({at:this.now(),type:body.status,actor:'worker',commit:next.candidate?.commit || null});
      if (['ready_to_release','needs_attention','shipped'].includes(next.status)) {delete next.lease;this.notify(next);}
    });
    if (!item.lease) await this.unlock(body.lease);
    return {item:publicItem(item)};
  }
  async reconcile(body) {
    const current=await this.item(body.id);
    if(current.approval?.hash!==body.approvalHash || current.candidate?.commit!==body.candidate?.commit || current.candidate?.artifactHash!==body.candidate?.artifactHash)fail(409,'receipt_mismatch','Release receipt does not match the approved candidate.');
    if(current.status==='shipped')return {ok:true};
    if(!['deploying','needs_attention'].includes(current.status))fail(409,'receipt_mismatch','This job is not awaiting a release receipt.');
    const item=await this.update(body.id,current.revision,next=>{
      next.status='shipped';next.release={version:next.candidate.commit.slice(0,12),at:this.now(),deployment:text(body.deployment,500,5)};
      delete next.lease;delete next.error;next.events.push({at:this.now(),type:'shipped',actor:'worker',commit:next.candidate.commit});this.notify(next);
    });
    if(current.lease)await this.unlock(current.lease.token);
    return {item:publicItem(item)};
  }
}
