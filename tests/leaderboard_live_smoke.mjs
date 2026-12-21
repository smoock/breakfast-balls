// Read-only production leaderboard check; starts a short-name round but submits no score.
import assert from 'node:assert/strict';
import { pressMenu } from './menu_actions.mjs';
import { mkdir } from 'node:fs/promises';
import { chromium } from 'playwright';
const url=process.env.WEB_URL || 'https://breakfast-balls.vercel.app';
await mkdir('test-results',{recursive:true});
const browser=await chromium.launch({channel: process.env.BROWSER_CHANNEL || 'chrome',headless:true});
const errors=[];
const state=(page,s)=>page.waitForFunction(s=>window.__breakfastBallsState?.state===s,s,{timeout:90000});
try {
 const page=await browser.newPage({viewport:{width:1440,height:1000}});
 page.on('pageerror',e=>errors.push(e.message));page.on('console',m=>{if(m.type()==='error')errors.push(m.text());});
 await page.goto(url);await page.locator('#play').click();await state(page,'menu');
 await pressMenu(page,'leaderboard');await state(page,'leaderboard');
 await page.waitForFunction(()=>window.__breakfastBallsState?.records_status?.startsWith('Shared across'),null,{timeout:30000});
 const board=await page.evaluate(()=>window.__breakfastBallsState.shared_records);
 assert(board.championship && board.club);
 await page.screenshot({path:'test-results/leaderboard-live.png'});
 await page.keyboard.press('Escape');await state(page,'menu');await pressMenu(page,'play');await state(page,'name_entry');
 await page.locator('#canvas').focus();
 for(let i=0;i<5;i++)await page.keyboard.press('Backspace',{delay:60});
 await page.waitForFunction(()=>window.__breakfastBallsState?.name_entry_value==='');
 await page.keyboard.type('Jo',{delay:80});
 await page.waitForFunction(()=>window.__breakfastBallsState?.name_entry_value==='JO');
 await pressMenu(page,'confirmname');await state(page,'aim');
 assert.equal(await page.evaluate(()=>window.__breakfastBallsState.player_tags[0]),'JO');
 assert.deepEqual(errors,[]);
 console.log('LEADERBOARD_LIVE: shared server records loaded, two-letter name starts round, zero browser errors.');
} finally {await browser.close();}
