import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp,mkdir,writeFile,symlink,rm,readFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import { sourceMap,mapHash,validateChanges,permittedChange,cleanEnvironment,sandboxArguments,codexPermissionArguments,verifyAgentSandbox,run } from '../tools/feedback_runtime.mjs';
test('worker environment does not inherit deployment, worker or payment secrets',()=>{process.env.FEEDBACK_WORKER_TOKEN='test-secret';process.env.VERCEL_TOKEN='test-secret';process.env.STRIPE_SECRET_KEY='test-secret';const env=cleanEnvironment();assert.equal(env.FEEDBACK_WORKER_TOKEN,undefined);assert.equal(env.VERCEL_TOKEN,undefined);assert.equal(env.STRIPE_SECRET_KEY,undefined);assert(env.PATH);delete process.env.FEEDBACK_WORKER_TOKEN;delete process.env.VERCEL_TOKEN;delete process.env.STRIPE_SECRET_KEY;});
test('Codex uses one native sandbox that loads Node test files while protecting private files',{
  skip:process.platform!=='darwin' || !process.env.TEST_CODEX_SANDBOX
},async()=>{
  const root=await mkdtemp(path.join(tmpdir(),'bb-codex-sandbox-'));
  const local=path.join(root,'.feedback-local'),job=path.join(root,'.feedback-workspaces','agent');
  try{
    await mkdir(local);await mkdir(job,{recursive:true});await writeFile(path.join(local,'secrets.json'),'fixture-only');
    const args=codexPermissionArguments(local,job,process.env.HOME);
    assert(!args.includes('--sandbox'));assert(!args.join(' ').includes('danger-full-access'));
    const result=await verifyAgentSandbox({codex:process.env.CODEX_EXECUTABLE || path.join(process.env.HOME,'.local/bin/codex'),node:process.execPath,localDirectory:local,jobDirectory:job,homeDirectory:process.env.HOME});
    assert.match(result,/preflight passed/);
    assert.match(result,/# pass 1/);
    await assert.rejects(readFile(path.join(job,'.feedback-sandbox-probe.test.cjs')),{code:'ENOENT'});
    await assert.rejects(readFile(path.join(root,'.feedback-sandbox-denied-probe')),{code:'ENOENT'});
  }finally{await rm(root,{recursive:true,force:true});}
});
test('release scope protects authentication, dependencies and existing regression checks',()=>{for(const file of ['server/feedback-auth.mjs','api/feedback.js','tools/feedback_worker.mjs','package.json','AGENTS.md','../other','game/../server/auth.mjs','game/.hidden','game/native.gdextension','web/feedback-admin.js'])assert.equal(permittedChange(file,true),false,file);assert.equal(permittedChange('tests/new.test.mjs',false),true);assert.equal(permittedChange('tests/existing.test.mjs',true),false);assert.equal(permittedChange('game/main.gd',true),true);});
test('candidate verification detects protected edits, symlinks, missing changes and stable hashes',async()=>{const root=await mkdtemp(path.join(tmpdir(),'bb-worker-policy-'));try{await mkdir(path.join(root,'game'));await mkdir(path.join(root,'tools'));await writeFile(path.join(root,'game/main.gd'),'original');await writeFile(path.join(root,'tools/release.mjs'),'trusted');const before=await sourceMap(root);assert.equal(mapHash(before),mapHash({...before}));await assert.rejects(validateChanges(root,before),/no source change/);await writeFile(path.join(root,'game/main.gd'),'changed');assert.deepEqual((await validateChanges(root,before)).changed,['game/main.gd']);await writeFile(path.join(root,'tools/release.mjs'),'weakened');await assert.rejects(validateChanges(root,before),/release controls/);await symlink('/etc/passwd',path.join(root,'game/external.gd'));await assert.rejects(sourceMap(root),/symlink/);}finally{await rm(root,{recursive:true,force:true});}});
test('macOS execution sandbox can read its job but not private worker credentials or canonical source writes',{skip:process.platform!=='darwin' || !process.env.TEST_MAC_SANDBOX},async()=>{const root=await mkdtemp(path.join(tmpdir(),'bb-worker-sandbox-'));const local=path.join(root,'.feedback-local'),job=path.join(local,'job');try{await mkdir(job,{recursive:true});await writeFile(path.join(local,'secrets.json'),'private');await writeFile(path.join(job,'allowed.txt'),'allowed');await writeFile(path.join(root,'canonical.txt'),'unchanged');const script=`const fs=require('fs');if(fs.readFileSync(${JSON.stringify(path.join(job,'allowed.txt'))},'utf8')!=='allowed')process.exit(2);let blocked=0;try{fs.readFileSync(${JSON.stringify(path.join(local,'secrets.json'))})}catch{blocked++}try{fs.writeFileSync(${JSON.stringify(path.join(root,'canonical.txt'))},'changed')}catch{blocked++}if(blocked!==2)process.exit(3);`;
await run('/usr/bin/sandbox-exec',[...sandboxArguments(local,job,process.env.HOME),process.execPath,'-e',script],{cwd:job});assert.equal(await readFile(path.join(root,'canonical.txt'),'utf8'),'unchanged');}finally{await rm(root,{recursive:true,force:true});}});

test('test sandbox loads nested Node test files without exposing ancestor contents',{
  skip:process.platform!=='darwin' || !process.env.TEST_MAC_SANDBOX
},async()=>{
  const root=await mkdtemp(path.join(tmpdir(),'bb-test-runner-'));
  const local=path.join(root,'.feedback-local'),job=path.join(local,'jobs','attempt','checkout');
  try{
    await mkdir(path.join(job,'tests'),{recursive:true});
    await writeFile(path.join(local,'secrets.json'),'fixture-only');
    await writeFile(path.join(root,'canonical.txt'),'unchanged');
    await symlink(path.join(local,'secrets.json'),path.join(job,'secret-link'));
    const fixture=`import test from 'node:test';import assert from 'node:assert/strict';import fs from 'node:fs';test('checkout traversal and protection',()=>{assert(fs.lstatSync(${JSON.stringify(local)}).isDirectory());const denied=e=>['EPERM','EACCES'].includes(e.code);assert.throws(()=>fs.readdirSync(${JSON.stringify(local)}),denied);assert.throws(()=>fs.readFileSync(${JSON.stringify(path.join(local,'secrets.json'))}),denied);assert.throws(()=>fs.readFileSync(${JSON.stringify(path.join(job,'secret-link'))}),denied);assert.throws(()=>fs.writeFileSync(${JSON.stringify(path.join(root,'canonical.txt'))},'changed'),denied);});`;
    await writeFile(path.join(job,'tests','probe.test.mjs'),fixture);
    const output=await run('/usr/bin/sandbox-exec',[...sandboxArguments(local,job,process.env.HOME),process.execPath,'--test','tests/probe.test.mjs'],{cwd:job});
    assert.match(output,/# pass 1/);assert.equal(await readFile(path.join(root,'canonical.txt'),'utf8'),'unchanged');
  }finally{await rm(root,{recursive:true,force:true});}
});
