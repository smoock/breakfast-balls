// Breakfast Balls • 60 fps motion graphics and offline edit
const {createCanvas,loadImage,Path2D,GlobalFonts}=require('@napi-rs/canvas')
const fs=require('node:fs'), path=require('node:path'), {once}=require('node:events')
const temp=process.env.CUT||'/private/tmp/bbcut', root=path.join(__dirname,'../../..')
const W=1920,H=1080, fps=60, output=createCanvas(W,H), ctx=output.getContext('2d')
let x=ctx
GlobalFonts.registerFromPath(path.join(__dirname,'Shrikhand-Regular.ttf'),'Shrikhand')
const cream='#fff6da', white='#fffdf1', gold='#ffca46', orange='#e68525', ink='#053229', line='#082b25', forest='#0b4a3b', pale='#c4e3bb'
const pi=Math.PI, sin=Math.sin, cos=Math.cos
let images=[], cards=[], frame=0, time=0
const clamp=n=>Math.max(0,Math.min(n,1)), ease=n=>1-(1-clamp(n))**3, smooth=n=>clamp(n)**2*(3-2*clamp(n)), mix=(a,b,n)=>a+(b-a)*n
function snap(n,r=1.45){let z=clamp(n)-1;return 1+(r+1)*z*z*z+r*z*z}
function local(px,py,s,angle,draw,alpha=1){
 if(s<.0001||alpha<=0)return
 x.save();x.translate(px,py);x.scale(s,s);x.rotate(angle*pi/180);x.globalAlpha*=clamp(alpha);draw();x.restore()
}
function trace(p,fill,stroke,w=1){
 let shape=new Path2D(p)
 if(fill){x.fillStyle=fill;x.fill(shape)}
 if(stroke){x.lineWidth=w;x.strokeStyle=stroke;x.lineJoin='round';x.lineCap='round';x.stroke(shape)}
}
function box(px,py,w,h,c,r=0){
 x.fillStyle=c
 if(!r)x.fillRect(px,py,w,h)
 else{x.beginPath();x.roundRect(px,py,w,h,r);x.fill()}
}
function oval(px,py,rx,ry,col,stroke,width){
 x.beginPath();x.ellipse(px,py,rx,ry,0,0,2*pi)
 if(col){x.fillStyle=col;x.fill()}
 if(stroke){x.lineWidth=width;x.strokeStyle=stroke;x.stroke()}
}
function dot(px,py,r,c){oval(px,py,r,r,c)}
function spark(px,py,r,c=gold,a=0){
 local(px,py,r/50,a,()=>trace('M0 -58 Q4 -6 45 0 Q5 4 0 58 Q-6 5 -45 0 Q-5 -5 0 -58Z',c))
}
function rays(px,py,t,b,hi,n=26){
 local(px,py,1,t*4,()=>{
  for(let i=0;i<n;i++){
   x.rotate(2*pi/n)
   let g=x.createLinearGradient(0,0,1320,0)
   g.addColorStop(0,b);g.addColorStop(1,hi)
   trace('M0 0L1510 -105 L1510 80Z',g)
  }
 })
}
function type(txt,size,px,py,col,tracking=0,weight=800,max=1900,face='Avenir Next'){
 x.save();x.translate(px,py);x.font=weight+' '+size+'px "'+face+'"';x.letterSpacing=tracking+'px'
 x.textAlign='center';x.textBaseline='alphabetic';x.fillStyle=col
 let bb=x.measureText(txt), sc=Math.min(1,max/bb.width)
 x.scale(sc,1);x.fillText(txt,tracking*.5,(bb.actualBoundingBoxAscent-bb.actualBoundingBoxDescent)*.5)
 x.restore()
}
function script(txt,sz,px,py,col=cream,max=1830,outline=.047,depth=.060,edge=ink){
 x.save();x.translate(px,py);x.font=sz+'px "Shrikhand"';x.textAlign='center'
 x.textBaseline='alphabetic'; x.lineJoin='round';x.lineCap='round'
 x.letterSpacing=(-sz*.014)+'px'
 let bb=x.measureText(txt), off=(bb.actualBoundingBoxAscent-bb.actualBoundingBoxDescent)/2
 x.scale(Math.min(1,max/bb.width),1)
 if(outline>0){
  x.strokeStyle=edge;x.lineWidth=sz*outline*2
  x.strokeText(txt,0,off+depth*sz);x.strokeText(txt,0,off)
  x.fillStyle=edge;x.fillText(txt,0,off+depth*sz)
 }
 x.fillStyle=col;x.fillText(txt,0,off);x.restore()
}
function swoop(px,py,w,h,col=gold){
 local(px,py,1,0,()=>{x.scale(w/600,h/40)
 trace('M-300 23C-189 -10 97 -40 298 -12C305 -8 302 -2 296 0C118 -8 -109 6 -295 29Z',col)})
}
function badge(t,blink=0){
 // Sunny-side cap on a dimpled golf ball. Drawn for the title lockup.
 local(0,0,1,4*sin(t*2.9)-7,()=>{
  trace('M-44 76 Q-40 92 -23 98 L-11 134 L15 134 L25 98 Q41 90 43 79Z',gold,line,7)
  oval(0,0,92,92,'#cad7bb',line,8)
  oval(-3,-7,88,87,white)
  for(const [u,v,d] of [[-71,12,7],[-60,25,6],[-67,36,5],[67,14,6],[56,28,7],[66,38,5],[1,71,5],[-16,67,5],[19,67,5],[-52,47,5]]){
    oval(u,v,d*.87,d,'#cdd9c1');oval(u+1,v+1,d*.68,d*.77,'#e5e9cc')
  }
  for(const a of [-1,1]){
   local(a*28,-5,1,0,()=>{
    if(a===1&&blink>0){
     trace('M-10 0Q1 -8 10 0',null,line,6)
    } else {oval(0,0,8.5,16,line);oval(-2,-7,2.6,4,white)}
    trace('M-12 -24 Q0 -32 10 -25',null,line,5)
   })
  }
  trace('M-38 20 Q-3 35 37 20 C18 65 -22 66 -38 20 Z',line,line,6)
  trace('M-19 40Q-7 29 19 39Q2 55 -19 40Z','#f28b57')
  trace('M-101 -39C-120 -43 -112 -69 -87 -80Q-79 -110 -38 -99 C-12 -118 45 -109 65 -94 Q98 -88 92 -75 C127 -54 109 -39 89 -41 Q56 -37 37 -44 C22 -51 3 -43 -10 -49 Q-37 -51 -56 -46 Q-73 -30 -101 -39Z','#e3a34b',line,8)
  trace('M-104 -47C-114 -51 -103 -68 -82 -77Q-79 -101 -36 -94 C-18 -112 42 -105 63 -90 Q96 -84 89 -72 C116 -55 102 -45 90 -48 Q57 -44 28 -54 Q-12 -48 -30 -57 Q-57 -55 -72 -46Q-88 -39 -104 -47Z',white)
  trace('M-51 -75C-43 -140 46 -140 53 -77C43 -59 -42 -56 -51 -75Z','#ffad19',line,6)
  trace('M-44 -81C-30 -127 28 -126 41 -84C22 -70 -23 -67 -44 -81Z',gold)
  trace('M-29 -91 Q-23 -103 -6 -105',null,white,8)
 })
}
function ornament(t){
 for(const a of [-1,1])local(a*156,-5,1,0,()=>{
  x.scale(a,1)
  for(let i=0;i<3;i++)local(i===1?8:0,(i-1)*38,1,8*(i-1),()=>{
   trace('M0 -7 L169 -3Q172 0 169 3L0 7Q-8 0 0 -7Z',gold)
  })
  spark(222,0,32+4*sin(t*5),cream)
 })
}
function gradient(a,b,c,d,colors){
 const g=x.createLinearGradient(a,b,c,d);colors.forEach(([k,v])=>g.addColorStop(k,v));return g
}
function sheet(w,h,fn){
 let before=x, s=createCanvas(w,h);x=s.getContext('2d');fn();x=before;return s
}
function paper(){
 let seed=12345678,rand=()=>{seed=(1664525*seed+1013904223)>>>0;return seed/4294967296}
 return sheet(W,H,()=>{
   let data=x.createImageData(W,H), buf=data.data
   for(let i=0;i<buf.length;i+=4){
     let v=rand()*245
     buf[i]=buf[i+1]=buf[i+2]=v;buf[i+3]=16
   }
   x.putImageData(data,0,0)
 })
}
let grain,titleType
function titleWords(){
 return sheet(1670,650,()=>{
  x.translate(835,325)
  for(let [shade,stroke,off] of [[gold,.100,12],[ink,.086,12],[ink,.086,0]]){
   box(-393,-98,shade===ink?758:762,169,shade)
   script('Breakfast',247,0,-98,shade,1490,stroke,0,shade)
   script('Balls.',304,0,111,shade,942,stroke,0,shade)
  }
  script('Breakfast',247,0,-98,cream,1490,.02,.028)
  script('Balls.',304,0,111,gold,942,.02,.028)
  for(let a of [-1,1]){
    spark(a*501,134,50,cream)
    spark(a*589,96,25,gold)
  }
 })
}
function title(t){
 const r=smooth(t/.25)
 box(0,0,W,H,'rgba(2,40,32,'+(.43+.35*r)+')')
 rays(960,442,t,'#c4ffc41c','#ffd75300',25)
 const vign=x.createRadialGradient(960,480,190,960,480,1200)
 vign.addColorStop(0,'#153a2800');vign.addColorStop(1,'#001d1bac')
 box(0,0,W,H,vign)
 let arrive=snap(t/.39,1.18), ctl=snap((t-.77)/.31,1.24)
 local(960,184+5*sin(t*2.9),arrive*.954,0,()=>{
   ornament(t)
   badge(t, (t>3.986&&t<4.2)?1:0)
 })
 let pop=snap((t-.055)/.42,1.26)
 local(960,516,.94*pop*(1+.015*sin(t*1.3)),(1-pop)*11-4,()=>{
  x.drawImage(titleType,-835,-325)
 })
 for(let [u,v,k] of [[285,316,1],[256,657,2],[1669,558,3],[1430,223,4],[519,209,0]]){
  spark(u,v,(13+22*Math.pow(Math.max(0,cos(t*3.4+k)),4))*clamp((t-.31)/.24),k%2?gold:cream,t*5)
 }
 local(960,849+66*(1-ctl),ctl,0,()=>{
  type('PLAY FREE IN YOUR DESKTOP BROWSER',36,0,0,gold,6,800)
  type('breakfast-balls.vercel.app',76,0,82,white,-.5,700)
 })
 x.drawImage(grain,0,0)
}
function card(i){
 let names=['Ernie Eggs','Thotty Scheffler','Rory Whacklroy','Ballin Morikowa','Jon Rahmlette','Bready Couples','Justin Thyme','Bubba Waffles']
 return sheet(720,820,()=>{
   let edge=['#ffca46','#fca395','#a1d2ec','#b3d494','#d2a8ec','#ffe1a4','#7ed5c4','#fea575'][i]
   box(0,0,720,820,ink,34);box(6,6,708,808,cream,30);box(18,18,684,784,ink,18)
   x.save();x.beginPath();x.roundRect(26,26,668,656,12);x.clip()
   x.drawImage(images[i],18,18,684,684)
   x.restore()
   x.save();x.beginPath();x.roundRect(25,25,670,770,13);x.clip()
   trace('M15 639 L704 599 L704 808 L10 808Z',ink)
   trace('M15 650 L704 611 L704 808 L10 808Z',edge)
   x.restore()
   type(names[i],60,360,713,ink,-1.5,800,614)
   spark(82,91,34,edge,6);spark(125,59,14,cream)
 })
}
function team(t){
 let zoom=smooth((t-2.10)/.38)
 box(0,0,W,H,forest)
 rays(960,516,t,'#448054bb','#cee7a409',27)
 local(960,113-100*zoom,snap(t/.28),-1.8,()=>{
  script('8 golfers.',135,0,0,cream,1000)
  spark(-385,0,37,gold);spark(385,0,37,gold)
 })
 const positions=[[402,397],[772,397],[1146,397],[1518,397],[402,796],[772,796],[1146,796],[1518,796]]
 for(let i of [0,1,3,4,5,6,7,2]){
  let [px,py]=positions[i]
  let entry=snap((t-.065*i-.03)/.38,1.19)
  let slope=[-5,1,4,6,-3,2,-1,4][i]+.68*sin(t*3+i)
  if(i==2){
   box(0,0,W,H,'rgba(0,24,19,'+zoom*.88+')')
   px=mix(px,532,zoom);py=mix(py,549,zoom)
   slope=mix(slope,-6+sin(t*2),zoom)
  }else{px+=zoom*(px-960)*.25;py+=zoom*(py-540)*.48}
  local(px,py+230*(1-entry),(.456+.004*t)*entry*(i==2?1+1.25*zoom:1),slope,()=>{
   x.shadowColor='#00161485';x.shadowOffsetY=10;x.shadowBlur=18
   x.drawImage(cards[i],-360,-410)
  })
 }
 local(1340,520,snap((t-2.26)/.30),-4,()=>{
   type('THE BIG HITTER',38,0,-227,cream,8,800)
   script('Rory',158,0,-101,cream,710)
   script('Whacklroy',139,0,31,gold,818)
   swoop(0,127,660,40,gold)
   local(0,226,snap((t-2.62)/.24),0,()=>{
     type('POWER',37,-243,0,cream,5,800)
     for(let i=0;i<10;i++)box(-116+i*40,-20,32,40, t>2.64+i*.038?gold:'#487b62',4)
     type('10',55,336,0,white,0,800)
   })
 })
 x.drawImage(grain,0,0)
}

function wipe(t,duration=.43,reverse=false){
 if(Math.abs(t)>.5*duration)return
 let z=(.5+t/duration)
 local(960,540,1,-9,()=>{
  if(reverse)x.scale(-1,1)
  let px=-2810+5620*z
  box(px-1160,-1500,2320,3000,ink)
  for(let sign of [-1,1]){
   box(px+sign*1160-70,-1500,140,3000,gold)
   box(px+sign*1275-46,-1500,92,3000,cream)
  }
  local(px,0,1.65,9,()=>badge(time))
 })
}
function titlebug(t){
 let s=snap(t/.17,.76)*smooth((1.31-t)/.12)
 local(1426,344-16*t,s,-6,()=>{
   script('Breakfast',124,0,-61,cream,802)
   script('Ball',128,0,49,gold,670)
   box(-285,139,570,69,ink,4)
   type('FIRST TEE DO-OVER',32,0,174,cream,5,800)
   spark(-252,71,29,gold,t*10)
   spark(248,65,37,cream,t*10)
 })
}
function holes(t){
 box(0,0,W,H,gradient(0,0,1410,0,[[0,'#00281fe6'],[.74,'#05292045'],[1,'#062d240e']]))
 local(497-42*ease(t/2),518,snap(t/.30,1.08),-5,()=>{
  type('MAGNOLIA PINES',43,0,-220,gold,6.2,800)
  script('18 holes.',173,0,-49,cream,820)
  swoop(0,83,636*ease((t-.1)/.39),57,gold)
 })
}
async function multishot(f){
 let t=f/60-21.5
 const pics=await Promise.all([0,1,2,3].map(a=>plate(f,'p'+a+'_')))
 for(let i=0;i<4;i++){
  let p=i*480, offset=680*smooth(1-(t-i*.052)/.24)
  x.save();x.beginPath()
  x.moveTo(i==0?0:p+57,0);x.lineTo(p+480+57,0)
  x.lineTo(i==3?1920:p+480-57,H);x.lineTo(p-57,H);x.closePath();x.clip()
  x.drawImage(pics[i],p-100,-offset,680,1080)
  if(offset>0)box(p-100,H-offset,682,offset,ink)
  if(i!==0)trace('M'+(p+57)+' 0L'+(p-57)+' 1080',null,cream,17)
  x.restore()
 }
 box(0,0,W,H,gradient(0,0,0,465,[[0,'#03231adb'],[1,'#09301e00']]))
 local(960,122,snap((t-.13)/.31),-2.3,()=>{
  script('Up to 4 players.',132,0,0,cream,1320)
  spark(596,-12,38,gold);spark(-596,-12,38,gold)
 })
 local(960,924,snap((t-.42)/.27),-2.3,()=>{
  box(-304,-49,608,98,ink,6)
  type('LOCAL  +  ONLINE',40,0,0,gold,7,800)
 })
}
function birdie(t){
 let a=snap((t-.03)/.24)
 box(0,0,W,H,gradient(970,0,1930,0,[[0,'#03271900'],[1,'#082b24a1']]))
 local(1417,466-25*t,a,-5,()=>{
  script('20 feet.',138,0,-49,cream,760)
  local(0,85,snap((t-.47)/.17),0,()=>{
    script('For birdie.',132,0,0,gold,780)
    swoop(0,110,612*ease((t-.81)/.24),42,cream)
  })
 })
}
function rewind(t){
 box(0,0,W,H,'#07261eb2')
 for(let j=0;j<H;j+=7)box(0,j,W,2,'rgba(255,253,193,.083)')
 for(let i=0;i<6;i++){
  let y=((i*397+1450*t)%1155)-46
  box(0,y,W,i%2?5:3,'#fff8df42')
 }
 local(960,528,snap(t/.155)*ease((.75-t)/.12),-5,()=>{
   local(0,0,1.52,0,()=>{
    for(let i=0;i<2;i++)local(-53+i*106-10*sin(t*20),0,1,0,()=>{
     trace('M -51 0L45 -58L45 58Z',gold,ink,8)
    })
   })

 })
}
function flash(t){
 if(t>=0&&t<.15)box(0,0,W,H,'rgba(255,243,188,'+(.26*(1-t/.15)**2)+')')
}
function impact(px,py,t,unit=1){
 if(t<0||t>.30)return
 let u=t/.3
 local(px,py,unit,0,()=>{
  for(let j=0;j<9;j++)local(0,0,1,j*40+12,()=>{
   let a=24+ease(u)*144
   let len=74*(1-u)
   trace('M '+a+' -7 l '+len+' 7 l '+(-len)+' 6Z',j%2?gold:cream)
  })
 },(1-u)**.58)
}
const num=f=>String(f).padStart(4,'0')
async function plate(f,pre=''){
 return await loadImage(path.join(temp,'frames',pre+num(f)+'.jpg'))
}
async function render(f){
 x.reset();x.imageSmoothingEnabled=true;x.imageSmoothingQuality='high'
 time=f/fps; frame=f
 if(f>=720&&f<960)team(time-12)
 else if(f>=1290&&f<1470)await multishot(f)
 else{
  let rf=f
  if(f>=279&&f<324)rf=Math.round(278-235*((f-279)/45))
  let picture=await plate(rf)
  x.drawImage(picture,0,0,W,H)
  if(f>=279&&f<324)rewind(time-4.65)
  if(f>=324&&f<399)titlebug(time-5.4)
  if(f>=600&&f<720)holes(time-10)
  if(f>=1650&&f<1740)birdie(time-27.5)
  if(f>=2040)title(time-34)
 }
 for(const beat of [1.5,5.4,6,10,18,25.5,34])flash(time-beat)
 impact(961,730,time-4,.62)
 impact(906,664,time-27.16,.44)
 impact(995,599,time-33.46,.78)
 wipe(time-12,.49);wipe(time-16,.4,true);wipe(time-24.5,.38)
 if(time>39.65)box(0,0,W,H,'rgba(2,20,17,'+smooth((time-39.65)/.35)+')')
}
async function poster(){
 const pic=await plate(440)
 box(0,0,W,H,ink)
 x.drawImage(pic,-260,0,W,H)
 box(0,0,W,H,gradient(0,0,1280,820,[[0,'#032e31a1'],[.67,'#0c50393a'],[1,'#10492022']]))
 rays(657,539,-.18,'#fffae632','#fff4c80d',22)
 // The name and cap stay clear of the video duration badge.
 let cut='M1305 -10L1980 -10L1980 1082L1042 1082Z'
 x.save()
 x.clip(new Path2D(cut))
 x.drawImage(images[0],931,-2,1192,1192)
 x.restore()
 trace('M1305 -10L1042 1082',null,cream,28)
 trace('M1285 -10L1022 1082',null,gold,18)
 for(let [a,b,c] of [[1357,177,32],[1406,136,13],[1830,686,37],[1865,621,15],[303,317,24],[1064,288,17]])
   spark(a,b,c,cream)
 local(620,202,1.08,0,()=>{ornament(0);badge(0)})
 local(607,527,.768,-6,()=>x.drawImage(titleType,-835,-325))
 local(593,864,1,-6,()=>{
   box(-379,-64,758,128,ink,6)
   type('LAUNCH TRAILER',59,0,0,gold,8,800)
 })
 x.drawImage(grain,0,0)
 fs.writeFileSync(path.join(__dirname,'../Breakfast Balls - Thumbnail.jpg'),output.toBuffer('image/jpeg',94))
}
async function main(){
 images=await Promise.all(Array.from({length:8},(_,i)=>loadImage(path.join(root,'game/assets/portraits/golfer-'+i+'.png'))))
 cards=images.map((_,i)=>card(i));grain=paper();titleType=titleWords()
 const args=process.argv.slice(2)
 if(args[0]==='poster')return poster()
 if(args[0]==='movie'){
  for(let f=+(args[1]||0);f<+(args[2]||2400);f++){
    await render(f)
    if(!process.stdout.write(output.data()))await once(process.stdout,'drain')
    if(f%120===0)console.error('Cut',f)
    if(f%60===0)global.gc?.()
  }
 }else{
  fs.mkdirSync(temp+'/style',{recursive:true})
  for(let key of args){
   let f=+key
   await render(f)
   fs.writeFileSync(temp+'/style/'+num(f)+'.jpg',output.toBuffer('image/jpeg',96))
  }
 }
}
main().catch(err=>{console.error(err);process.exit(1)})
