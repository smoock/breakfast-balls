'use strict';
const $=id=>document.getElementById(id);
let items=[],nextOffset=null,filter='review',busy=false;
const labels={needs_review:'Needs review',approved:'Approved · queued',implementing:'Implementing',testing:'Testing',ready_to_release:'Ready to playtest',deploying:'Releasing',shipped:'Shipped',needs_attention:'Needs your attention',declined:'Declined'};
const reviewStates=['needs_review','needs_attention','ready_to_release'];
function message(value,error=false){$('message').textContent=value;$('message').classList.toggle('error',error);$('message').hidden=!value;}
async function api(op,data={}){
  const response=await fetch('/api/feedback',{method:'POST',headers:{'Content-Type':'application/json'},credentials:'same-origin',body:JSON.stringify({op,...data}),cache:'no-store'});
  const result=await response.json();
  if(!response.ok){if(response.status===401){$('signin').hidden=false;$('workspace').hidden=true;}throw new Error(result.message || 'Request failed.');}
  return result;
}
function element(tag,props={},content){const node=document.createElement(tag);Object.assign(node,props);if(content!==undefined)node.textContent=content;return node;}
function button(label,handler,className=''){const b=element('button',{type:'button',className},label);b.addEventListener('click',()=>run(handler,b));return b;}
async function run(action,source){if(busy)return;busy=true;if(source)source.disabled=true;message('');try{await action();}catch(error){message(error.name==='NotAllowedError' ? 'Passkey request cancelled or unavailable. Please try again.' : error.message,true);}finally{busy=false;if(source)source.disabled=false;}}
const decode=s=>Uint8Array.from(atob(s.replace(/-/g,'+').replace(/_/g,'/')),c=>c.charCodeAt(0));
const encode=b=>btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'');
function optionsFromJSON(options,registration){const value={...options,challenge:decode(options.challenge)};if(registration)value.user={...value.user,id:decode(value.user.id)};for(const field of ['excludeCredentials','allowCredentials'])if(value[field])value[field]=value[field].map(c=>({...c,id:decode(c.id)}));return value;}
function credentialJSON(c){const response={clientDataJSON:encode(c.response.clientDataJSON)};for(const name of ['attestationObject','authenticatorData','signature','userHandle'])if(c.response[name])response[name]=encode(c.response[name]);if(c.response.getTransports)response.transports=c.response.getTransports();return {id:c.id,rawId:encode(c.rawId),type:c.type,authenticatorAttachment:c.authenticatorAttachment,response,clientExtensionResults:c.getClientExtensionResults()};}
async function passkey(register=false,adding=false){
  if(!window.PublicKeyCredential)throw new Error('This browser does not support passkeys. Use a current Chrome or Safari browser.');
  const start=await api(register?'register_options':'login_options',register?{secret:adding?undefined:$('setup-code').value,recovery:!adding && $('recover').checked}:{});
  const credential=register ? await navigator.credentials.create({publicKey:optionsFromJSON(start.options,true)}) : await navigator.credentials.get({publicKey:optionsFromJSON(start.options,false)});
  if(!credential)throw new Error('No passkey was returned.');
  await api(register?'register_verify':'login_verify',{challengeId:start.challengeId,response:credentialJSON(credential)});
  $('setup-code').value='';await session();message(register?'Owner passkey saved.':'Welcome back.');
}
async function session(){const state=await api('session');$('signin').hidden=state.authenticated;$('workspace').hidden=!state.authenticated;$('login').hidden=!state.enrolled;$('setup').open=!state.enrolled;if(state.authenticated){await load();await notificationState();}}
async function load(append=false){
  const result=await api('list',{offset:append?nextOffset:0});items=append?[...items,...result.items]:result.items;nextOffset=result.nextOffset;
  const online=result.worker && Date.now()-result.worker.lastSeen<300000;
  $('worker').textContent=online?'Your Mac worker is online.':'Worker offline · approvals are saved until your Mac is available.';
  $('more').hidden=nextOffset===null;render();
}
function field(card,label,value,max,cls=''){const id='field-'+crypto.randomUUID();card.append(element('label',{htmlFor:id},label));const input=element('textarea',{id,value,maxLength:max,className:cls});card.append(input);return input;}
function render(){
  $('review-count').textContent=items.filter(i=>reviewStates.includes(i.status)).length;
  const target=new URL(location.href).searchParams.get('id');
  const visible=items.filter(i=>filter==='all' || (filter==='review'?reviewStates.includes(i.status):filter==='closed'?['shipped','declined'].includes(i.status):['approved','implementing','testing','deploying'].includes(i.status)));
  const list=$('items');list.replaceChildren();
  if(!visible.length){const empty=element('div',{className:'empty'});empty.append(element('strong',{},'All caught up.'),element('p',{},'New player feedback will land here.'));list.append(empty);return;}
  for(const item of visible){
    const card=element('article',{className:'card',id:'feedback-'+item.id});
    const top=element('div',{className:'item-top'});top.append(element('span',{},`${item.original.kind.toUpperCase()} · ${new Date(item.createdAt).toLocaleDateString()}`),element('span',{className:'badge '+item.status},labels[item.status]));card.append(top,element('h3',{},item.original.title),element('p',{className:'original'},item.original.description));
    const context=element('div',{className:'context'});for(const [key,value] of Object.entries(item.original.context))context.append(element('span',{},`${key}: ${Array.isArray(value)?value.map(v=>Number(v).toFixed(1)).join(', '):value}`));card.append(context);
    if(item.error && item.status==='needs_attention')card.append(element('p',{className:'error-detail'},item.error));
    if(['needs_review','needs_attention','approved'].includes(item.status)){
      const brief=field(card,'Approved change brief',item.brief,6000);const checks=field(card,'Acceptance checks',item.checks,3000,'checks');
      const label=element('label',{},'After the checks pass');const release=element('select',{'ariaLabel':'After the checks pass'});release.append(element('option',{value:'automatic'},'Publish automatically'),element('option',{value:'playtest'},'Let me playtest before publishing'));release.value=item.releaseMode;label.append(release);card.append(label);
      const actions=element('div',{className:'actions'});
      actions.append(button('Accept as is',async()=>{await decide(item,{action:'accept',brief:item.original.description,checks:checks.value,releaseMode:release.value});},'primary'),button('Accept with changes',async()=>{await decide(item,{action:'accept',brief:brief.value,checks:checks.value,releaseMode:release.value});}),button('Decline',async()=>{await decide(item,{action:'decline',note:''});},'danger'));card.append(actions);
    } else {
      const details=element('details');details.append(element('summary',{},'Approved brief & checks'),element('p',{className:'original'},item.approval?.brief || item.brief),element('p',{className:'original'},item.approval?.checks || item.checks));card.append(details);
    }
    if(item.candidate){const evidence=element('details',{open:item.status==='ready_to_release'});evidence.append(element('summary',{},'Tested change'),element('p',{},item.candidate.summary || 'Regression checks passed.'),element('p',{className:'muted'},'Commit '+item.candidate.commit.slice(0,12)));if(item.candidate.preview){let url;try{url=new URL(item.candidate.preview);}catch{}if(url?.protocol==='https:' && url.hostname.endsWith('.vercel.app'))evidence.append(element('a',{href:url.href,target:'_blank',rel:'noopener'},'Open playable preview'));}card.append(evidence);}
    if(item.status==='ready_to_release'){const actions=element('div',{className:'actions'});actions.append(button('Approve this release',()=>decide(item,{action:'release'}),'primary'),button('Decline',()=>decide(item,{action:'decline',note:''}),'danger'));card.append(actions);}
    if(item.status==='shipped')card.append(element('p',{},'Live in version '+item.release.version));
    const history=element('details');history.append(element('summary',{},'Activity'));const events=element('ol',{className:'history'});for(const event of item.events)events.append(element('li',{},`${new Date(event.at).toLocaleString()} · ${event.type.replaceAll('_',' ')} · ${event.actor}`));history.append(events);card.append(history);list.append(card);
  }
  if(target && document.getElementById('feedback-'+target))document.getElementById('feedback-'+target).scrollIntoView({block:'nearest'});
}
async function decide(item,data){await api('review',{id:item.id,revision:item.revision,...data});await load();message(data.action==='decline'?'Feedback declined.':data.action==='release'?'Release approved. The worker will publish this tested change.':'Approved. Your decision is saved.');}
async function registration(){if(!('serviceWorker' in navigator) || !('PushManager' in window) || !('Notification' in window))throw new Error('Push is unavailable here. On iPhone, add this inbox to your Home Screen first.');return navigator.serviceWorker.register('/admin/sw.js',{scope:'/admin/'});}
async function notificationState(){
  if(!('Notification' in window)){$('notification-status').textContent='On iPhone, add this inbox to your Home Screen to enable notifications.';return;}
  const reg=await registration().catch(()=>null);const subscription=reg ? await reg.pushManager.getSubscription() : null;
  $('test-notification').hidden=!subscription;$('notifications').textContent=subscription?'Reconnect notifications':'Enable notifications';
  $('notification-status').textContent=subscription?'This device is subscribed to review updates.':Notification.permission==='denied'?'Notifications are blocked. Allow them in browser site settings.':'Get an alert when a review needs your attention.';
}
async function enableNotifications(){
  if(!('Notification' in window))throw new Error('Open this inbox in Chrome on Android, or install it on your iPhone Home Screen.');
  // Permission request is directly tied to this button, before network requests.
  const permission=await Notification.requestPermission();if(permission!=='granted')throw new Error('Notifications were not enabled. You can allow them in browser site settings.');
  const config=await api('push_config');if(!config.enabled)throw new Error('Push is not configured on the server yet.');
  await registration();const reg=await navigator.serviceWorker.ready;
  const subscription=await reg.pushManager.getSubscription() || await reg.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:decode(config.publicKey)});
  await api('push_subscribe',{subscription:subscription.toJSON()});await notificationState();message('Notifications enabled on this device. Use Send test to check delivery.');
}
$('login').onclick=()=>run(()=>passkey(),$('login'));$('register').onclick=()=>run(()=>passkey(true),$('register'));$('add-passkey').onclick=()=>run(()=>passkey(true,true),$('add-passkey'));
$('refresh').onclick=()=>run(()=>load(),$('refresh'));$('more').onclick=()=>run(()=>load(true),$('more'));$('logout').onclick=()=>run(async()=>{await api('logout');items=[];$('items').replaceChildren();await session();},$('logout'));
$('notifications').onclick=()=>run(enableNotifications,$('notifications'));
$('test-notification').onclick=()=>run(async()=>{const reg=await registration();const sub=await reg.pushManager.getSubscription();const result=await api('push_test',{endpoint:sub?.endpoint});if(!result.sent || result.failed)throw new Error('Test delivery failed. Try reconnecting notifications.');message('Test notification sent.');},$('test-notification'));
$('disable-notifications').onclick=()=>run(async()=>{const reg=await registration();const sub=await reg.pushManager.getSubscription();if(sub){await api('push_unsubscribe',{endpoint:sub.endpoint});await sub.unsubscribe();}await notificationState();message('Notifications disabled on this device.');},$('disable-notifications'));
for(const b of document.querySelectorAll('[data-filter]'))b.onclick=()=>{filter=b.dataset.filter;document.querySelectorAll('[data-filter]').forEach(n=>n.setAttribute('aria-pressed',String(n===b)));render();};
if(new URL(location.href).searchParams.has('id')){filter='all';document.querySelectorAll('[data-filter]').forEach(n=>n.setAttribute('aria-pressed',String(n.dataset.filter===filter)));}
run(session);
