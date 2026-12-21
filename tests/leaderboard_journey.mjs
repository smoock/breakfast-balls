import assert from 'node:assert/strict';
import { pressMenu } from './menu_actions.mjs';
import { mkdir } from 'node:fs/promises';
import { randomBytes } from 'node:crypto';
import { chromium } from 'playwright';
import courses from '../game/courses.json' with { type: 'json' };
const url=process.env.WEB_URL || 'http://127.0.0.1:8062';
if (!['localhost','127.0.0.1'].includes(new URL(url).hostname)) throw Error('This test creates records: use only the local development server.');
await mkdir('test-results',{recursive:true});
const browser=await chromium.launch({channel: process.env.BROWSER_CHANNEL || 'chrome',headless:true});
const errors=[];
async function open(context) {
  const page=await context.newPage();
  page.on('pageerror',e=>errors.push(e.message));
  page.on('console',m=>{if(m.type()==='error' && !m.text().includes('net::ERR_FAILED'))errors.push(m.text());});
  await page.goto(url); await page.locator('#play').click();
  await state(page,'menu'); await page.locator('#landing').waitFor({state:'hidden'}); return page;
}
const state=(page,s)=>page.waitForFunction(s=>window.__breakfastBallsState?.state===s,s,{timeout:90000});
const snap=page=>page.evaluate(()=>window.__breakfastBallsState);
async function board(page) { await pressMenu(page,'leaderboard'); await state(page,'leaderboard'); await page.waitForFunction(()=>window.__breakfastBallsState?.records_status?.startsWith('Shared across')); }
async function choose(page,index) {
  await page.keyboard.press('Escape'); await state(page,'menu');
  await pressMenu(page,'courses');
  await page.waitForFunction(()=>window.__breakfastBallsState?.course_preview>=0);
  await pressMenu(page,`course:${index}`);
  await page.waitForFunction(id=>window.__breakfastBallsState?.course_preview===id,index);
  await pressMenu(page,'choosecourse');
  await page.waitForFunction(id=>window.__breakfastBallsState?.course_id===id && window.__breakfastBallsState.course_preview===-1,courses[index].id);
}
try {
 const a=await browser.newContext({viewport:{width:1440,height:1000}});
 const b=await browser.newContext({viewport:{width:1440,height:1000}});
 const first=await open(a);
 const response=await first.request.post(url+'/api/leaderboard',{data:{op:'submit',events:[
  {id:randomBytes(16).toString('hex'),kind:'longest_drive',name:'JO',value:321,tees:0},
  {id:randomBytes(16).toString('hex'),kind:'front_nine',name:'SAM',value:33,tees:1},
 ]}}); assert.equal(response.status(),200);
 assert.equal((await response.json()).course_id,'magnolia');
 await board(first);
 assert.equal((await snap(first)).course_id,'magnolia');
 assert.equal((await snap(first)).shared_records.championship.longest_drive.name,'JO');
 await first.screenshot({path:'test-results/leaderboard-shared-championship.png'});
 const second=await open(b); await board(second);
 assert.deepEqual((await snap(first)).shared_records,(await snap(second)).shared_records);
 await pressMenu(second,'recordtees:1');
 await second.screenshot({path:'test-results/leaderboard-shared-club.png'});
 console.log('PASS independent browsers display the same shared records and tee books');
 for (let i=1;i<courses.length;i++) {
  const course_id=courses[i].id;
  const result=await first.request.post(url+'/api/leaderboard',{data:{op:'submit_course',course_id,events:[
   {id:randomBytes(16).toString('hex'),kind:'longest_drive',name:'ACE',value:321+i,tees:0,course_id},
  ]}});
  assert.equal(result.status(),200);
  await choose(second,i); await board(second);
  const books=(await snap(second)).shared_records;
  assert.equal(books.championship.longest_drive.value,321+i);
  assert.equal(books.club.front_nine.name,'-----');
 }
 assert.equal((await snap(first)).shared_records.championship.longest_drive.value,321);
 await second.screenshot({path:'test-results/leaderboard-course.png'});
 console.log('PASS each selected course has an independent championship and club book');
 await first.keyboard.press('Escape'); await state(first,'menu');
 await pressMenu(first,'play'); await state(first,'name_entry');
 for(let i=0;i<5;i++)await first.keyboard.press('Backspace');
 await first.keyboard.press('Enter');
 assert.equal((await snap(first)).state,'name_entry');
 await first.keyboard.type('Jo');
 await first.waitForFunction(()=>window.__breakfastBallsState?.name_entry_value==='JO');
 await first.screenshot({path:'test-results/leaderboard-short-name.png'});
 await pressMenu(first,'confirmname'); await state(first,'aim');
 assert.equal((await snap(first)).player_tags[0],'JO');
 await first.keyboard.press('Tab'); await state(first,'scorecard');
 await first.screenshot({path:'test-results/leaderboard-short-name-scorecard.png'});
 console.log('PASS blank names stay in entry; two-letter name starts via Continue and appears on the scorecard');
 // Explicit service-unavailable response exercises cached UI without browser network errors.
 await choose(second,2);
 await second.route('**/api/leaderboard',route=>route.fulfill({status:200,contentType:'application/json',body:JSON.stringify({error:'offline'})}));
 await pressMenu(second,'leaderboard'); await state(second,'leaderboard');
 await second.waitForFunction(()=>window.__breakfastBallsState?.records_status?.startsWith('Offline'));
 assert.equal((await snap(second)).shared_records.championship.longest_drive.value,323);
 await choose(second,0);
 await pressMenu(second,'leaderboard'); await state(second,'leaderboard');
 await second.waitForFunction(()=>window.__breakfastBallsState?.records_status?.startsWith('Offline'));
 assert.equal((await snap(second)).shared_records.championship.longest_drive.value,321);
 await second.screenshot({path:'test-results/leaderboard-offline.png'});
 await second.unroute('**/api/leaderboard');
 await second.keyboard.press('Escape'); await state(second,'menu'); await board(second);
 console.log('PASS offline display preserves cached shared records and recovers');
 assert.deepEqual(errors,[]);
 console.log('LEADERBOARD_JOURNEY: passed, zero browser errors.');
} finally { await browser.close(); }
