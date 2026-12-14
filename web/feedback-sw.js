// No inbox or game caching: private data always comes from authenticated requests.
self.addEventListener('install',()=>self.skipWaiting());
self.addEventListener('activate',event=>event.waitUntil(self.clients.claim()));
self.addEventListener('push',event=>{
  let data={};try{data=event.data?.json() || {};}catch{}
  const path=typeof data.url==='string' && /^\/admin\/feedback(?:\?id=[a-f0-9]{32})?$/.test(data.url) ? data.url : '/admin/feedback';
  event.waitUntil(self.registration.showNotification(data.title || 'Breakfast Balls · Review requested',{
    body:data.body || 'New feedback is ready for your review.',tag:data.tag || 'breakfast-feedback',icon:'/admin/icon.png',badge:'/admin/icon.png',data:{path},renotify:false
  }));
});
self.addEventListener('notificationclick',event=>{
  event.notification.close();
  const path=event.notification.data?.path || '/admin/feedback';
  event.waitUntil((async()=>{
    const url=new URL(path,self.location.origin).href;
    const windows=await self.clients.matchAll({type:'window',includeUncontrolled:true});
    for(const client of windows){if(new URL(client.url).origin===self.location.origin && new URL(client.url).pathname.startsWith('/admin/')){await client.navigate(url);return client.focus();}}
    return self.clients.openWindow(url);
  })());
});
