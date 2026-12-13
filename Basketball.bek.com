<!DOCTYPE html>
<html lang="ru"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<title>Бросок — баскетбольный симулятор</title>
<style>html,body{margin:0;height:100%;background:#06070a;overflow:hidden;display:flex;align-items:center;justify-content:center}canvas{display:block;touch-action:none;cursor:crosshair}</style>
</head><body><canvas id="c" width="1280" height="720"></canvas>
<script>
const cv=document.getElementById('c'),g=cv.getContext('2d'),W=1280,H=720;
function fit(){const s=Math.min(innerWidth/W,innerHeight/H);cv.style.width=W*s+'px';cv.style.height=H*s+'px'}
addEventListener('resize',fit);fit();
// Масштаб: 100 px = 1 м. Кольцо 3.05 м, 3-очковая 6.75 м
const FY=650,HX=1010,RY=345,RW=52,BX=HX+RW+6,R=14,G=980,BASE=HX+RW/2+120,TH=HX+RW/2-675,FT=BASE-580;
let px=430,st='hold',b={x:0,y:0,vx:0,vy:0,a:0,w:0},sx=px,scored=false,scT=0,tmr=0,pts=0,att=0,mk=0,streak=0,best=0,toast='',tt=0,sway=0,drag=null,shootT=9,keys={};
const hand=()=>[px+14,FY-208];
function reset(){st='hold';scored=false;const h=hand();b={x:h[0],y:h[1],vx:0,vy:0,a:0,w:0}}reset();

// ---- звук ----
let ac;function snd(t,v=1){try{ac=ac||new AudioContext();const n=ac.currentTime;
 if(t==2){const len=ac.sampleRate*.35,buf=ac.createBuffer(1,len,ac.sampleRate),d=buf.getChannelData(0);for(let i=0;i<len;i++)d[i]=(Math.random()*2-1)*Math.pow(1-i/len,2.5);
  const s=ac.createBufferSource(),f=ac.createBiquadFilter(),gn=ac.createGain();s.buffer=buf;f.type='highpass';f.frequency.value=2500;gn.gain.value=.25;s.connect(f).connect(gn).connect(ac.destination);s.start();return}
 const o=ac.createOscillator(),gn=ac.createGain();o.type=t?'triangle':'sine';o.frequency.setValueAtTime(t?520:140,n);o.frequency.exponentialRampToValueAtTime(t?300:55,n+.18);
 gn.gain.setValueAtTime(.4*v,n);gn.gain.exponentialRampToValueAtTime(.001,n+(t?.35:.2));o.connect(gn).connect(ac.destination);o.start();o.stop(n+.4)}catch(e){}}

// ---- фон (рисуется один раз) ----
const bg=document.createElement('canvas');bg.width=W;bg.height=H;(function(){const c=bg.getContext('2d');
 let q=c.createLinearGradient(0,0,0,600);q.addColorStop(0,'#070910');q.addColorStop(1,'#1a1f2e');c.fillStyle=q;c.fillRect(0,0,W,600);
 let s=7;const rnd=()=>(s=s*16807%2147483647)/2147483647;
 for(let r=0;r<7;r++){const y=150+r*62;c.fillStyle=`rgba(${20+r*4},${24+r*4},${36+r*5},1)`;c.fillRect(0,y,W,60);
  for(let i=0;i<150;i++){const x=rnd()*W,hh=10+rnd()*12;c.fillStyle=`hsla(${rnd()*360|0},25%,${18+rnd()*22}%,.55)`;c.beginPath();c.arc(x,y+30+rnd()*22,hh*.55,0,7);c.fill();
   if(rnd()<.05){c.fillStyle='rgba(255,255,255,.55)';c.fillRect(x,y+20+rnd()*30,2,2)}}}
 for(const lx of[200,640,1080]){q=c.createRadialGradient(lx,0,5,lx,0,560);q.addColorStop(0,'rgba(255,240,205,.34)');q.addColorStop(1,'rgba(255,240,205,0)');c.fillStyle=q;c.fillRect(0,0,W,600)}
 c.fillStyle='#0d0f15';c.fillRect(0,556,W,46);c.fillStyle='#c7332b';c.fillRect(0,556,W,3);
 c.fillStyle='#e8e4da';c.font='700 22px Georgia,serif';for(let i=0;i<5;i++)c.fillText('ГОРОДСКАЯ ЛИГА',40+i*260,588);
 // паркет
 q=c.createLinearGradient(0,600,0,H);q.addColorStop(0,'#b57a3c');q.addColorStop(.5,'#cf9552');q.addColorStop(1,'#8c5a27');c.fillStyle=q;c.fillRect(0,600,W,120);
 for(let y=600;y<H;y+=7){c.fillStyle=`rgba(40,20,0,${.05+rnd()*.12})`;c.fillRect(0,y,W,1)}
 for(let y=600;y<H;y+=7)for(let x=rnd()*120;x<W;x+=90+rnd()*140){c.fillStyle='rgba(30,15,0,.2)';c.fillRect(x,y,1,7)}
 // краска
 c.fillStyle='rgba(150,32,38,.62)';c.beginPath();c.moveTo(FT+8,600);c.lineTo(BASE+4,600);c.lineTo(BASE+10,H);c.lineTo(FT-18,H);c.fill();
 c.strokeStyle='rgba(255,255,255,.9)';c.lineWidth=4;
 const L=(x,a,b2)=>{c.beginPath();c.moveTo(x,a);c.lineTo(x-24,b2);c.stroke()};L(FT+14,600,H);L(TH+14,600,H);L(BASE+8,600,H);
 c.lineWidth=3;c.beginPath();c.moveTo(FT+8,600);c.lineTo(BASE,600);c.stroke();c.beginPath();c.moveTo(TH+14,600);c.lineTo(BASE,600);c.stroke();
 q=c.createLinearGradient(0,600,0,H);q.addColorStop(0,'rgba(255,255,255,.18)');q.addColorStop(.3,'rgba(255,255,255,0)');c.fillStyle=q;c.fillRect(0,600,W,120);
 // стойка
 const px2=BASE+90;q=c.createLinearGradient(px2-9,0,px2+9,0);q.addColorStop(0,'#555c6b');q.addColorStop(.5,'#9aa3b5');q.addColorStop(1,'#3b4150');c.fillStyle=q;c.fillRect(px2-9,300,18,300);
 c.fillRect(BX+4,RY-46,px2-BX,12);c.fillStyle='#1f232d';c.fillRect(px2-20,570,40,32);
})();

// ---- ввод ----
addEventListener('keydown',e=>keys[e.key.toLowerCase()]=1);addEventListener('keyup',e=>keys[e.key.toLowerCase()]=0);
const pt=e=>{const r=cv.getBoundingClientRect();return[(e.clientX-r.left)*W/r.width,(e.clientY-r.top)*H/r.height]};
cv.addEventListener('pointerdown',e=>{if(st!='hold')return;const[x,y]=pt(e);drag={sx:x,sy:y,x,y};cv.setPointerCapture(e.pointerId)});
cv.addEventListener('pointermove',e=>{if(drag){[drag.x,drag.y]=pt(e)}});
cv.addEventListener('pointerup',()=>{if(!drag)return;const v=vel();drag=null;if(Math.hypot(v[0],v[1])<260)return;
 st='fly';att++;sx=px;b.vx=v[0];b.vy=v[1];b.w=-7;tmr=0;shootT=0;snd(0,.3)});
function vel(){let vx=(drag.sx-drag.x)*5,vy=(drag.sy-drag.y)*5,m=Math.hypot(vx,vy);if(m>1350){vx*=1350/m;vy*=1350/m}return[vx,vy]}

// ---- физика ----
function hit(cx,cy,rr){const dx=b.x-cx,dy=b.y-cy,d=Math.hypot(dx,dy),m=R+rr;if(d<m&&d>0){const nx=dx/d,ny=dy/d;b.x=cx+nx*m;b.y=cy+ny*m;const vn=b.vx*nx+b.vy*ny;
 if(vn<0){b.vx-=1.55*vn*nx;b.vy-=1.55*vn*ny;b.vx*=.97;b.w+=b.vx*.01;snd(1,Math.min(1,-vn/600))}}}
function step(h){const py=b.y;b.vy+=G*h;b.x+=b.vx*h;b.y+=b.vy*h;b.a+=b.w*h;
 hit(HX,RY,3);hit(HX+RW,RY,3);
 if(b.x+R>BX&&b.x-R<BX+8&&b.y>RY-86&&b.y<RY+32&&b.vx>0){b.x=BX-R;b.vx*=-.5;b.vy*=.92;snd(1,.8)}
 if(!scored&&py<RY&&b.y>=RY&&b.vy>0&&b.x>HX+4&&b.x<HX+RW-4){scored=true;scT=tmr;mk++;streak++;best=Math.max(best,streak);const p=sx<TH?3:2;pts+=p;sway=1;
  toast=p==3?'+3  Трёхочковый!':'+2  Точный бросок';if(streak>=3)toast+='  ·  серия '+streak;tt=1.6;snd(2)}
 if(scored&&b.y>RY&&b.y<RY+90&&b.x>HX&&b.x<HX+RW){b.vx*=.985}
 if(b.y+R>FY){b.y=FY-R;if(b.vy>140){snd(0,Math.min(1,b.vy/700))}b.vy=Math.abs(b.vy)>140?-b.vy*.74:0;b.vx*=.93;b.w=b.vx/R}}
function update(dt){shootT+=dt;sway=Math.max(0,sway-dt*.9);tt=Math.max(0,tt-dt);
 if(st=='hold'){const m=(keys.d||keys.arrowright?1:0)-(keys.a||keys.arrowleft?1:0);px=Math.min(900,Math.max(140,px+m*250*dt));const h=hand();b.x=h[0];b.y=h[1];b.vx=b.vy=0}
 else if(st=='fly'){tmr+=dt;for(let i=0;i<5;i++)step(dt/5);
  const slow=Math.hypot(b.vx,b.vy)<35&&b.y>=FY-R-1;
  if((tmr>1.2&&slow)||tmr>7||b.x>W+60||b.x<-60||(scored&&tmr-scT>1.5)){if(!scored)streak=0;reset()}}}

// ---- отрисовка ----
function drawBall(x,y,a){g.save();g.translate(x,y);g.rotate(a);const q=g.createRadialGradient(-5,-6,2,0,0,R);q.addColorStop(0,'#f7a04b');q.addColorStop(.6,'#d4621a');q.addColorStop(1,'#6e2a09');
 g.fillStyle=q;g.beginPath();g.arc(0,0,R,0,7);g.fill();g.clip();g.strokeStyle='#1a0c04';g.lineWidth=1.6;g.beginPath();g.moveTo(-R,0);g.lineTo(R,0);g.moveTo(0,-R);g.lineTo(0,R);g.stroke();
 g.beginPath();g.arc(-R*1.2,0,R*.95,-1.1,1.1);g.stroke();g.beginPath();g.arc(R*1.2,0,R*.95,Math.PI-1.1,Math.PI+1.1);g.stroke();g.restore()}
function drawPlayer(){const x=px,t=Math.min(1,shootT/.25),ext=st=='hold'?0:Math.max(0,1-shootT/.7);
 g.fillStyle='rgba(0,0,0,.35)';g.beginPath();g.ellipse(x,FY+6,34,8,0,0,7);g.fill();
 g.lineCap='round';g.strokeStyle='#1b2236';g.lineWidth=15;g.beginPath();g.moveTo(x-9,FY-92);g.lineTo(x-12,FY-4);g.moveTo(x+9,FY-92);g.lineTo(x+14,FY-4);g.stroke();
 g.strokeStyle='#d7dbe6';g.lineWidth=6;g.beginPath();g.moveTo(x-12,FY-4);g.lineTo(x-20,FY);g.moveTo(x+14,FY-4);g.lineTo(x+24,FY);g.stroke();
 let q=g.createLinearGradient(x-24,0,x+24,0);q.addColorStop(0,'#a8232b');q.addColorStop(1,'#5e1015');g.fillStyle=q;
 g.beginPath();g.moveTo(x-22,FY-100);g.lineTo(x+22,FY-100);g.lineTo(x+18,FY-168);g.lineTo(x-18,FY-168);g.fill();
 g.fillStyle='#14182a';g.fillRect(x-22,FY-110,44,20);g.fillStyle='#e8c9a0';g.beginPath();g.arc(x+3,FY-188,15,0,7);g.fill();
 g.fillStyle='#2a1a10';g.beginPath();g.arc(x+1,FY-193,15,Math.PI,0);g.fill();
 const sh=[x+6,FY-160],hd=st=='hold'?hand():[x+14+ext*20,FY-208-ext*70];g.strokeStyle='#e8c9a0';g.lineWidth=10;g.beginPath();g.moveTo(...sh);g.lineTo(sh[0]+(hd[0]-sh[0])*.55+6,sh[1]+(hd[1]-sh[1])*.55+14);g.lineTo(...hd);g.stroke();
 g.fillStyle='#fff';g.font='700 18px Georgia,serif';g.textAlign='center';g.fillText('23',x,FY-130);g.textAlign='left'}
function drawHoop(){const s=Math.sin(performance.now()/55)*sway*5;
 g.fillStyle='rgba(190,215,235,.22)';g.fillRect(BX,RY-86,8,118);g.strokeStyle='rgba(255,255,255,.85)';g.lineWidth=2;g.strokeRect(BX,RY-86,8,118);
 g.strokeStyle='#e8541e';g.lineWidth=2;g.strokeRect(BX-2,RY-30,10,26);
 g.strokeStyle='#d9481b';g.lineWidth=5;g.lineCap='round';g.beginPath();g.moveTo(HX,RY);g.lineTo(BX,RY);g.stroke();
 g.strokeStyle='rgba(245,245,245,.62)';g.lineWidth=1.3;const top=[HX+2,HX+RW-2],bot=[HX+RW*.3+s,HX+RW*.7+s],rows=5;
 for(let i=0;i<=8;i++){const f=i/8;g.beginPath();g.moveTo(top[0]+(top[1]-top[0])*f,RY+2);g.quadraticCurveTo(top[0]+(top[1]-top[0])*f+s*.6,RY+30,bot[0]+(bot[1]-bot[0])*f,RY+58);g.stroke();
  g.beginPath();g.moveTo(top[0]+(top[1]-top[0])*f,RY+2);g.quadraticCurveTo(top[0]+(top[1]-top[0])*(1-f)+s*.6,RY+30,bot[0]+(bot[1]-bot[0])*(1-f),RY+58);g.stroke()}
 for(let r=1;r<=rows;r++){const y=RY+r*11,k=r/rows,l=top[0]+(bot[0]-top[0])*k+3,rr=top[1]+(bot[1]-top[1])*k-3;g.beginPath();g.moveTo(l,y);g.lineTo(rr,y+Math.sin(r)*s*.2);g.stroke()}}
function frame(now){const dt=Math.min(.033,(now-(frame.t||now))/1000);frame.t=now;update(dt);
 g.drawImage(bg,0,0);
 // тень мяча
 const hh=Math.max(0,FY-b.y),sc=Math.max(.35,1-hh/520);g.fillStyle=`rgba(0,0,0,${.32*sc})`;g.beginPath();g.ellipse(b.x,FY+6,R*1.5*sc,R*.4*sc,0,0,7);g.fill();
 drawPlayer();drawHoop();
 if(drag&&st=='hold'){const v=vel();let x=b.x,y=b.y,vx=v[0],vy=v[1];for(let i=0;i<26;i++){vy+=G*.035;x+=vx*.035;y+=vy*.035;g.fillStyle=`rgba(255,255,255,${.7-i*.026})`;g.beginPath();g.arc(x,y,3.2,0,7);g.fill()}
  const p=Math.hypot(v[0],v[1])/1350;g.fillStyle='rgba(0,0,0,.5)';g.fillRect(px-40,FY+22,80,7);g.fillStyle=`hsl(${120-p*120},80%,55%)`;g.fillRect(px-40,FY+22,80*p,7)}
 drawBall(b.x,b.y,b.a);
 // сетка поверх мяча
 if(st=='fly'){g.save();g.beginPath();g.rect(HX-4,RY+3,RW+8,70);g.clip();g.strokeStyle='rgba(245,245,245,.5)';g.lineWidth=1.3;g.beginPath();for(let i=0;i<8;i++){g.moveTo(HX+2+i*6.5,RY+3);g.lineTo(HX+RW*.3+i*3.5,RY+58)}g.stroke();g.restore()}
 g.strokeStyle='#ff6a2b';g.lineWidth=5;g.beginPath();g.moveTo(HX-3,RY);g.lineTo(HX+3,RY);g.stroke();
 // виньетка
 const v=g.createRadialGradient(W/2,H/2,H*.45,W/2,H/2,W*.7);v.addColorStop(0,'rgba(0,0,0,0)');v.addColorStop(1,'rgba(0,0,0,.55)');g.fillStyle=v;g.fillRect(0,0,W,H);
 // HUD
 g.fillStyle='rgba(10,12,18,.72)';g.fillRect(28,24,300,112);g.fillStyle='#c7332b';g.fillRect(28,24,5,112);
 g.fillStyle='#f3efe6';g.font='700 56px Georgia,serif';g.fillText(pts,50,86);g.font='15px system-ui,sans-serif';g.fillStyle='#aab';g.fillText('очки',50,108);
 g.fillStyle='#f3efe6';g.font='600 18px system-ui,sans-serif';g.fillText(`Попадания ${mk}/${att}`,160,52);g.fillText(`Точность ${att?Math.round(mk/att*100):0}%`,160,80);g.fillText(`Серия ${streak} (рекорд ${best})`,160,108);
 const dist=Math.abs(HX+RW/2-px)/100;g.font='600 17px system-ui,sans-serif';g.fillStyle=px<TH?'#ffd166':'#cfd3dd';g.fillText(`${dist.toFixed(1)} м · ${px<TH?'трёхочковый':'двухочковый'}`,px-52,FY+52);
 if(tt>0){g.globalAlpha=Math.min(1,tt);g.fillStyle='#fff';g.font='700 44px Georgia,serif';g.textAlign='center';g.fillText(toast,W/2,200-(1.6-tt)*18);g.textAlign='left';g.globalAlpha=1}
 g.fillStyle='rgba(235,235,240,.75)';g.font='16px system-ui,sans-serif';g.fillText('A / D или ←/→ — двигаться  ·  потяни мышью или пальцем назад и отпусти — бросок',28,H-22);
 requestAnimationFrame(frame)}
requestAnimationFrame(frame);
</script></body></html>
