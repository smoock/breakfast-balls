#!/usr/bin/env node
import { mkdir,readFile,writeFile,access,chmod,rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import { randomBytes,createHash } from 'node:crypto';
import webpush from 'web-push';
import { sourceMap,mapHash,copySources,jsonFile,run } from './feedback_runtime.mjs';

const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const local=path.join(root,'.feedback-local');await mkdir(local,{recursive:true,mode:0o700});await chmod(local,0o700);
const args=process.argv.slice(2);const option=name=>{const i=args.indexOf(name);return i<0?null:args[i+1];};
const origin=option('--origin') || 'https://breakfast-balls.vercel.app';
if(new URL(origin).origin!==origin || !origin.startsWith('https://'))throw Error('Use a canonical HTTPS origin.');
const secretPath=path.join(local,'secrets.json');let secrets;
try{secrets=JSON.parse(await readFile(secretPath,'utf8'));}catch(e){if(e.code!=='ENOENT')throw e;
  const keys=webpush.generateVAPIDKeys();secrets={setupCode:randomBytes(32).toString('base64url'),recoveryCode:randomBytes(32).toString('base64url'),workerToken:randomBytes(32).toString('base64url'),vapidPublic:keys.publicKey,vapidPrivate:keys.privateKey};await jsonFile(secretPath,secrets);
}
const configPath=path.join(local,'config.json');let config={};try{config=JSON.parse(await readFile(configPath,'utf8'));}catch(e){if(e.code!=='ENOENT')throw e;}
config={...config,root,origin,scope:'smoocks-projects',project:'breakfast-balls',workerId:'breakfast-balls-mac',pollSeconds:120,
  codex:option('--codex') || config.codex || path.join(process.env.HOME,'.local/bin/codex'),
  godot:option('--godot') || config.godot || path.join(process.env.HOME,'Downloads/Godot.app/Contents/MacOS/Godot'),
  vercel:option('--vercel') || config.vercel,python:option('--python') || config.python || 'python3',node:process.execPath};
if(args.includes('--baseline')){
  try{await access(path.join(local,'worker.pid'));throw Error('Stop the worker before refreshing its baseline.');}catch(e){if(e.code!=='ENOENT')throw e;}
  const repository=path.join(local,'repository');const files=await sourceMap(root);await mkdir(repository,{recursive:true});
  try{await access(path.join(repository,'.git'));}catch{await run('git',['init','-b','codex/feedback-live'],{cwd:repository});}
  for(const name of Object.keys(await sourceMap(repository)))if(!(name in files))await rm(path.join(repository,name));
  await copySources(root,repository,files);
  await run('git',['config','user.name','Breakfast Balls feedback worker'],{cwd:repository});await run('git',['config','user.email','feedback@breakfast-balls.local'],{cwd:repository});
  await run('git',['add','--all'],{cwd:repository});
  const status=await run('git',['status','--porcelain'],{cwd:repository});if(status.trim())await run('git',['commit','-m','Snapshot approved Breakfast Balls source baseline'],{cwd:repository});
  config.baselineSourceHash=mapHash(files);config.baselineCommit=(await run('git',['rev-parse','HEAD'],{cwd:repository})).trim();
  console.log('Saved a separate release baseline. Your working branch and uncommitted changes are untouched.');
}
await jsonFile(configPath,config);
if(args.includes('--configure-staging')){
  if(!config.vercel)throw Error('Pass --vercel with the pinned Vercel executable path.');
  const metadata=JSON.parse(await readFile(path.join(root,'builds/vercel/.vercel/project.json'),'utf8'));
  const request=async(endpoint,extra=[])=>{
    const result=await run(config.vercel,['api',endpoint,'--scope',config.scope,'--raw',...extra],{cwd:path.join(root,'builds/vercel'),input:'{}'});
    return JSON.parse(result.slice(result.indexOf('{')));
  };
  let project=await request('/v9/projects/'+metadata.projectId);
  const token=data=>Object.keys(data.protectionBypass || {}).find(key=>data.protectionBypass[key].scope==='automation-bypass');
  if(!token(project))project=await request('/v1/projects/'+metadata.projectId+'/protection-bypass',['--method','PATCH','--input','-','--header','Content-Type: application/json']);
  secrets.stagingBypass=token(project);
  if(!secrets.stagingBypass)throw Error('Vercel did not return an automation bypass token.');
  await jsonFile(secretPath,secrets);
  console.log('Configured private staging access for trusted release checks.');
}
const esc=s=>s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;');
await writeFile(path.join(local,'owner-setup.html'),`<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Breakfast Balls · Owner setup</title><style>body{font:17px/1.6 system-ui;max-width:680px;margin:50px auto;padding:24px;background:#f7f4e9;color:#173d33}code{display:block;overflow-wrap:anywhere;background:#e3eadc;padding:16px;border-radius:8px}a{color:#173d33}h1{font:38px Georgia}</style><h1>Your review clubhouse.</h1><p>Open <a href="${esc(origin)}/admin/feedback">the review inbox</a> on your Android phone. Expand <b>First-time setup</b>, paste this code, and create your owner passkey.</p><h2>One-time setup code</h2><code>${secrets.setupCode}</code><p>After signing in, tap <b>Enable notifications</b>, allow Chrome notifications, then use <b>Send test</b>. You can add the inbox to your Home Screen.</p><h2>Recovery code</h2><code>${secrets.recoveryCode}</code><p>Store this in your password manager. Recovery replaces existing passkeys and signs out old sessions. This file is private, ignored by Git, and never deployed.</p>`,{mode:0o600});
if(args.includes('--publish-env')){
  if(!config.vercel)throw Error('Pass --vercel with the pinned Vercel executable path.');
  const hash=s=>createHash('sha256').update(s).digest('hex');
  const values={FEEDBACK_ORIGIN:origin,FEEDBACK_SETUP_HASH:hash(secrets.setupCode),FEEDBACK_RECOVERY_HASH:hash(secrets.recoveryCode),FEEDBACK_WORKER_TOKEN:secrets.workerToken,FEEDBACK_VAPID_PUBLIC_KEY:secrets.vapidPublic,FEEDBACK_VAPID_PRIVATE_KEY:secrets.vapidPrivate};
  for(const [name,value] of Object.entries(values)){
    await run(config.vercel,['env','add',name,'production','--yes','--force','--scope',config.scope],{cwd:path.join(root,'builds/vercel'),input:value+'\n',timeout:60000});
    console.log('Configured '+name+' in production.');
  }
}
console.log('Private setup instructions: '+path.join(local,'owner-setup.html'));
console.log('Inbox: '+origin+'/admin/feedback');
