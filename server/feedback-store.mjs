import { RedisRoomStore } from './redis-store.mjs';

// Independent namespace: feedback never inherits room expiry or touches scores.
const PREFIX = 'bb:feedback:v1:';
const SAVE = `local raw=redis.call('GET',KEYS[1])
local revision=raw and cjson.decode(raw).revision or -1
if revision~=tonumber(ARGV[1]) then return 0 end
redis.call('SET',KEYS[1],ARGV[2])
if tonumber(ARGV[3])>0 then redis.call('EXPIRE',KEYS[1],ARGV[3]) end
if ARGV[4]~='' then
 local item=cjson.decode(ARGV[2])
 redis.call('ZADD',KEYS[2],ARGV[5],ARGV[4])
 if item.status=='approved' then redis.call('ZADD',KEYS[3],item.updatedAt,ARGV[4]) else redis.call('ZREM',KEYS[3],ARGV[4]) end
 if item.lease and (item.status=='implementing' or item.status=='testing' or item.status=='deploying') then redis.call('ZADD',KEYS[4],item.lease['until'],ARGV[4]) else redis.call('ZREM',KEYS[4],ARGV[4]) end
 if item.notification and item.notification.sentVersion<item.notification.version then redis.call('ZADD',KEYS[5],item.notification.nextAt or 0,ARGV[4]) else redis.call('ZREM',KEYS[5],ARGV[4]) end
end
return 1`;
const TAKE = `local value=redis.call('GET',KEYS[1]); if value then redis.call('DEL',KEYS[1]) end; return value`;
export class FeedbackRedisStore extends RedisRoomStore {
  async read(key) { const value=await this.command(['GET',PREFIX+key]); return value ? JSON.parse(value) : null; }
  async take(key) { const value=await this.command(['EVAL',TAKE,1,PREFIX+key]); return value ? JSON.parse(value) : null; }
  async save(key, revision, value, ttl=0) {
    return await this.command(['EVAL',SAVE,5,PREFIX+key,PREFIX+'index',PREFIX+'approved',PREFIX+'active',PREFIX+'push',revision,JSON.stringify(value),ttl,
      key.startsWith('item:') ? key.slice(5) : '',value.createdAt || 0])===1;
  }
  async remove(key) { await this.command(['DEL',PREFIX+key]); }
  async ids(offset=0, count=100) { return this.command(['ZREVRANGE',PREFIX+'index',offset,offset+count-1]); }
  async pending(kind,now,count=20) { return this.command(['ZRANGEBYSCORE',PREFIX+kind,'-inf',now,'LIMIT',0,count]); }
  async limit(key,count,seconds) { return super.rateLimit('feedback:'+key,count,seconds); }
}

export class FeedbackMemoryStore {
  constructor({now=Date.now}={}) { this.values=new Map(); this.rates=new Map(); this.now=now; }
  async read(key) {
    const item=this.values.get(key);
    if (!item || item.expires && item.expires<=this.now()) { this.values.delete(key); return null; }
    return structuredClone(item.value);
  }
  async take(key) {
    const entry=this.values.get(key);this.values.delete(key);
    return entry && (!entry.expires || entry.expires>this.now()) ? structuredClone(entry.value) : null;
  }
  async save(key,revision,value,ttl=0) {
    // Do not await between read and write: mirrors the atomic Redis script.
    const entry=this.values.get(key);
    const old=entry && (!entry.expires || entry.expires>this.now()) ? entry.value : null;
    if ((old?.revision ?? -1)!==revision) return false;
    this.values.set(key,{value:structuredClone(value),expires:ttl ? this.now()+ttl*1000 : 0}); return true;
  }
  async remove(key) { this.values.delete(key); }
  async ids(offset=0,count=100) {
    return [...this.values.entries()].filter(([key])=>key.startsWith('item:'))
      .sort((a,b)=>b[1].value.createdAt-a[1].value.createdAt).slice(offset,offset+count).map(([key])=>key.slice(5));
  }
  async limit(key,count,seconds) {
    let value=this.rates.get(key);
    if (!value || value.until<=this.now()) { value={count:0,until:this.now()+seconds*1000}; this.rates.set(key,value); }
    return ++value.count<=count;
  }
  async pending(kind,now,count=20) {
    const items=[...this.values.entries()].filter(([key])=>key.startsWith('item:')).map(([,entry])=>entry.value);
    const score=item=>kind==='approved' ? item.updatedAt : kind==='active' ? item.lease.until : item.notification.nextAt;
    return items.filter(item=>kind==='approved' ? item.status==='approved' : kind==='active' ? ['implementing','testing','deploying'].includes(item.status) && item.lease : item.notification && item.notification.sentVersion<item.notification.version)
      .filter(item=>score(item)<=now).sort((a,b)=>score(a)-score(b)).slice(0,count).map(item=>item.id);
  }
}

export function feedbackStore(env=process.env) {
  return new FeedbackRedisStore({url:env.KV_REST_API_URL || env.UPSTASH_REDIS_REST_URL,
    token:env.KV_REST_API_TOKEN || env.UPSTASH_REDIS_REST_TOKEN});
}
