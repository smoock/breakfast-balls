import { readdir,readFile,writeFile,mkdir,lstat,copyFile,chmod,rename,rm } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { realpathSync } from 'node:fs';

export const sourceDirectories=['game','web','api','server','tests','tools','references'];
export const sourceFiles=['project.godot','export_presets.cfg','package.json','package-lock.json','.gitignore','AGENTS.md','README.md','WEB.md','ONLINE.md','LEADERBOARD.md','DONATIONS.md','FEEDBACK.md'];
export async function sourceMap(root) {
  const files={};
  async function visit(relative){
    const absolute=path.join(root,relative);let stat;try{stat=await lstat(absolute);}catch(e){if(e.code==='ENOENT')return;throw e;}
    if(stat.isSymbolicLink())throw Error('Source symlinks are not supported: '+relative);
    if(stat.isDirectory()){for(const name of (await readdir(absolute)).sort())if(!['__pycache__','.godot','node_modules'].includes(name))await visit(path.join(relative,name));}
    else if(!/\.(import|uid|blend1)$/.test(relative) && path.basename(relative)!=='.DS_Store')files[relative]=createHash('sha256').update(await readFile(absolute)).digest('hex');
  }
  for(const name of [...sourceDirectories,...sourceFiles])await visit(name);
  return files;
}
export function mapHash(files){return createHash('sha256').update(JSON.stringify(Object.entries(files).sort(([a],[b])=>a.localeCompare(b)))).digest('hex');}
export async function copySources(from,to,files){for(const name of Object.keys(files)){const target=path.join(to,name);await mkdir(path.dirname(target),{recursive:true});await copyFile(path.join(from,name),target);}}
export async function jsonFile(file,value,mode=0o600){await mkdir(path.dirname(file),{recursive:true});const temp=file+'.tmp';await writeFile(temp,JSON.stringify(value,null,2)+'\n',{mode});await chmod(temp,mode);await rename(temp,file);}
export function cleanEnvironment(extra={}) {
  const env={};for(const key of ['PATH','HOME','USER','LOGNAME','SHELL','TMPDIR','LANG','LC_ALL','DISPLAY'])if(process.env[key])env[key]=process.env[key];
  return {...env,...extra};
}
export function run(command,args,{cwd,env=cleanEnvironment(),input='',timeout=300000,log,onChild,label=path.basename(command)}={}) {
  return new Promise((resolve,reject)=>{
    const child=spawn(command,args,{cwd,env,stdio:['pipe','pipe','pipe'],detached:true});onChild?.(child);
    let output='';const append=data=>{const value=data.toString();output=(output+value).slice(-2000000);log?.write(value);};
    child.stdout.on('data',append);child.stderr.on('data',append);
    const timer=setTimeout(()=>{try{process.kill(-child.pid,'SIGTERM');}catch{}setTimeout(()=>{try{process.kill(-child.pid,'SIGKILL');}catch{}},5000).unref();},timeout);
    child.on('error',error=>{clearTimeout(timer);reject(error);});
    child.on('close',code=>{clearTimeout(timer);onChild?.(null);if(code!==0)reject(Object.assign(Error(`${label} failed (${code ?? 'timeout'}). See the saved run log.`),{output}));else resolve(output);});
    child.stdin.on('error',()=>{});child.stdin.end(input);
  });
}
export function permittedChange(name,existed) {
  if(name.includes('..') || path.isAbsolute(name) || name.split('/').some(p=>p.startsWith('.')))return false;
  if(name.startsWith('game/'))return !name.endsWith('.gdextension');
  if(['web/shell.html','web/online.js','web/online.css'].includes(name))return true;
  if(name.startsWith('tests/') && !existed && /\.(gd|mjs)$/.test(name))return true;
  return false;
}
export async function validateChanges(directory,before) {
  const after=await sourceMap(directory);const changed=[...new Set([...Object.keys(before),...Object.keys(after)])].filter(name=>before[name]!==after[name]);
  if(!changed.length)throw Error('The agent produced no source change.');
  if(changed.length>40)throw Error('The change exceeds the 40-file automatic release limit.');
  for(const name of changed)if(!permittedChange(name,name in before))throw Error(`Owner attention required: ${name} changes release controls, backend code, dependencies, or existing regression tests.`);
  return {after,changed};
}
export function sandboxArguments(localDirectory,jobDirectory,homeDirectory) {
  localDirectory=realpathSync(localDirectory);jobDirectory=realpathSync(jobDirectory);homeDirectory=realpathSync(homeDirectory);
  const quote=value=>JSON.stringify(value);
  // Trusted test processes need metadata on each ancestor to resolve their entry
  // files. Allow only that traversal, while keeping private file contents denied.
  const blocked=[path.join(homeDirectory,'Library/Keychains'),path.join(homeDirectory,'Library/Application Support/com.vercel.cli'),path.join(homeDirectory,'.vercel'),path.join(homeDirectory,'.ssh'),path.join(homeDirectory,'.aws')];
  const ancestors=[];for(let parent=path.dirname(jobDirectory);parent.startsWith(localDirectory);parent=path.dirname(parent))ancestors.push(parent);
  const outsideJob=`(require-all (subpath ${quote(localDirectory)}) (require-not (subpath ${quote(jobDirectory)})))`;
  const rule=`(version 1)(allow default)(deny file-read-data file-read-xattr file-write* ${outsideJob})`+
    `(deny file-read-metadata (require-all ${outsideJob} ${ancestors.map(parent=>`(require-not (literal ${quote(parent)}))`).join(' ')}))`+
    `(deny file-write* (require-all (subpath ${quote(path.dirname(localDirectory))}) (require-not (subpath ${quote(jobDirectory)}))))`+
    blocked.map(folder=>`(deny file-read* file-write* (subpath ${quote(folder)}))`).join('');
  return ['-p',rule];
}

export function codexPermissionArguments(localDirectory,jobDirectory,homeDirectory) {
  localDirectory=realpathSync(localDirectory);jobDirectory=realpathSync(jobDirectory);homeDirectory=realpathSync(homeDirectory);
  const workspaces=realpathSync(path.join(path.dirname(localDirectory),'.feedback-workspaces'));
  if(path.dirname(jobDirectory)!==workspaces)throw Error('Agent checkout must be directly inside .feedback-workspaces.');
  const filesystem={[path.dirname(localDirectory)]:'read',[localDirectory]:'deny',[jobDirectory]:'write'};
  for(const name of ['Library/Keychains','Library/Application Support/com.vercel.cli','.vercel','.ssh','.aws','.codex/auth.json'])
    filesystem[path.join(homeDirectory,name)]='deny';
  const paths=Object.entries(filesystem).map(([key,value])=>`${JSON.stringify(key)}=${JSON.stringify(value)}`).join(',');
  // One TOML table preserves dots and spaces in absolute paths in CLI overrides.
  return ['-c','default_permissions="feedback"','-c',`permissions.feedback={extends=":workspace",filesystem={${paths}},network={enabled=false}}`];
}

export async function verifyAgentSandbox({codex,node,localDirectory,jobDirectory,homeDirectory,log}) {
  const args=codexPermissionArguments(localDirectory,jobDirectory,homeDirectory);
  const probe=path.join(jobDirectory,'.feedback-sandbox-probe');
  const entry=probe+'.test.cjs';
  const script=`const fs=require('fs');fs.writeFileSync(${JSON.stringify(probe)},'ok');fs.unlinkSync(${JSON.stringify(probe)});let blocked=0;try{fs.readFileSync(${JSON.stringify(path.join(localDirectory,'secrets.json'))})}catch(e){if(['EACCES','EPERM'].includes(e.code))blocked++}try{fs.readdirSync(${JSON.stringify(localDirectory)})}catch(e){if(['EACCES','EPERM'].includes(e.code))blocked++}try{fs.writeFileSync(${JSON.stringify(path.join(path.dirname(localDirectory),'.feedback-sandbox-denied-probe'))},'denied',{flag:'wx'})}catch(e){if(['EACCES','EPERM'].includes(e.code))blocked++}if(blocked!==3)throw Error('Worker sandbox isolation check failed');console.log('Agent sandbox preflight passed: Node test files execute, credentials and canonical source remain protected.');`;
  // A real entry file catches denied ancestor metadata that node -e misses.
  await writeFile(entry,script,{flag:'wx',mode:0o600});
  try{return await run(codex,[...args,'sandbox','-P','feedback','--',node,'--test',entry],{cwd:jobDirectory,log,timeout:30000});}
  finally{await rm(entry,{force:true});await rm(probe,{force:true});}
}
