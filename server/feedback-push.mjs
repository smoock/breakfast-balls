import webpush from 'web-push';
import { hash,fail } from './feedback.mjs';

export function validateSubscription(subscription) {
  let url;
  try {url=new URL(subscription.endpoint);}catch{fail(400,'invalid_subscription','Invalid notification subscription.');}
  // A subscription is an outbound request target. Limit it to browser push services.
  const host=url.hostname;
  const allowed=host==='fcm.googleapis.com' || host==='updates.push.services.mozilla.com' || host.endsWith('.push.services.mozilla.com') || host.endsWith('.push.apple.com');
  if(!allowed || url.protocol!=='https:' || url.port || url.username || url.password || url.hash || url.href.length>2000)fail(400,'invalid_subscription','Unsupported browser push endpoint.');
  if(!/^[\w-]{87}$/.test(subscription.keys?.p256dh || '') || !/^[\w-]{22}$/.test(subscription.keys?.auth || ''))fail(400,'invalid_subscription','Invalid notification keys.');
  return {endpoint:url.href,keys:{p256dh:subscription.keys.p256dh,auth:subscription.keys.auth}};
}
export class FeedbackPush {
  constructor(store,env=process.env,{send=webpush.sendNotification,now=Date.now}={}) {this.store=store;this.env=env;this.send=send;this.now=now;}
  enabled() {return !!(this.env.FEEDBACK_VAPID_PUBLIC_KEY && this.env.FEEDBACK_VAPID_PRIVATE_KEY && this.env.FEEDBACK_ORIGIN);}
  async subscribe(subscription) {
    if(!this.enabled())fail(503,'push_unavailable','Push notifications have not been configured yet.');
    const value=validateSubscription(subscription);
    for(let i=0;i<5;i++) {
      const old=await this.store.read('subscriptions') || {revision:-1,devices:{}};
      const id=hash(value.endpoint);
      if(!old.devices[id] && Object.keys(old.devices).length>=10)fail(400,'device_limit','Notification device limit reached. Disable an older device first.');
      const next={revision:old.revision+1,devices:{...old.devices,[id]:value}};
      if(await this.store.save('subscriptions',old.revision,next))return {ok:true};
    }
    fail(409,'busy','Notifications changed. Try again.');
  }
  async remove(endpoint) {
    for(let i=0;i<5;i++) {
      const old=await this.store.read('subscriptions');if(!old)return;
      const devices={...old.devices};delete devices[hash(endpoint)];
      if(await this.store.save('subscriptions',old.revision,{revision:old.revision+1,devices}))return;
    }
  }
  async deliver(message,onlyEndpoint=null) {
    if(!this.enabled())return {sent:0,failed:0};
    const devices=Object.values((await this.store.read('subscriptions'))?.devices || {}).filter(d=>!onlyEndpoint || d.endpoint===onlyEndpoint);
    const results=await Promise.all(devices.map(async subscription=>{
      try {
        await this.send(subscription,JSON.stringify(message),{TTL:86400,urgency:'normal',timeout:4000,
          vapidDetails:{subject:this.env.FEEDBACK_ORIGIN,publicKey:this.env.FEEDBACK_VAPID_PUBLIC_KEY,privateKey:this.env.FEEDBACK_VAPID_PRIVATE_KEY}});
        return true;
      }catch(error){
        if([404,410].includes(error.statusCode)){await this.remove(subscription.endpoint);return null;}
        return false;
      }
    }));
    return {sent:results.filter(v=>v===true).length,failed:results.filter(v=>v===false).length};
  }
  async flush(id) {
    let item=await this.store.read('item:'+id);
    const note=item?.notification;
    if(!this.enabled() || !note || note.sentVersion>=note.version || note.nextAt>this.now())return;
    // Lease the outbox separately from the job; tag also collapses duplicate deliveries.
    const lockKey='push-lock:'+id;const lock=await this.store.read(lockKey);
    if(lock?.until>this.now())return;
    if(!await this.store.save(lockKey,lock?.revision ?? -1,{revision:(lock?.revision ?? -1)+1,until:this.now()+30000},60))return;
    const titles={needs_review:'Review requested',needs_attention:'Your input is needed',ready_to_release:'Ready to playtest',shipped:'Change shipped'};
    const result=await this.deliver({title:'Breakfast Balls · '+(titles[item.status] || 'Feedback update'),body:'Open your inbox to review the update.',
      tag:`feedback-${id}-${note.version}`,url:`/admin/feedback?id=${id}`});
    for(let i=0;i<5;i++) {
      item=await this.store.read('item:'+id);
      if(!item || item.notification.version!==note.version)break;
      const next=structuredClone(item);next.revision++;
      next.notification.attempts++;
      if(!result.failed && result.sent)next.notification.sentVersion=note.version;
      next.notification.nextAt=this.now()+Math.min(3600000,60000*2**Math.min(next.notification.attempts,6));
      if(await this.store.save('item:'+id,item.revision,next))break;
    }
  }
  async flushPending() {
    const ids=await this.store.pending('push',this.now(),8);
    for(const id of ids)await this.flush(id);
  }
}
