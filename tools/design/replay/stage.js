// The replay mock's script: timeline, camera, sound-free logic. See mock.py.
const $=s=>document.querySelector(s),W=1002,H=668,TAU=Math.PI*2;
const clamp=(v,a=0,b=1)=>Math.max(a,Math.min(b,v)),ease=v=>{v=clamp(v);return v*v*(3-2*v)},mix=(a,b,f)=>a+(b-a)*f;
const opt=n=>$(`input[name=${n}]:checked`).value,on=id=>$('#'+id).checked;
const rnd=i=>{const x=Math.sin(i*127.1+11.7)*43758.5453;return x-Math.floor(x)};
let show,u=0,playing=false,rate=1,last=0,heard=0;

/* ---- one world: both continents on one plane, in yards ---- */
const CONT={1414:[0,0,36800,24533],1415:[22000,0,35200,23467]};
const NAMES={1411:'Durotar',1412:'Mulgore',1413:'The Barrens',1416:'Alterac Mountains',1417:'Arathi Highlands',1418:'Badlands',1419:'Blasted Lands',1420:'Tirisfal Glades',1421:'Silverpine Forest',1422:'Western Plaguelands',1423:'Eastern Plaguelands',1424:'Hillsbrad Foothills',1425:'The Hinterlands',1427:'Searing Gorge',1428:'Burning Steppes',1429:'Elwynn Forest',1430:'Deadwind Pass',1431:'Duskwood',1432:'Loch Modan',1433:'Redridge',1434:'Stranglethorn Vale',1435:'Swamp of Sorrows',1437:'Wetlands',1439:'Darkshore',1440:'Ashenvale',1441:'Thousand Needles',1442:'Stonetalon',1444:'Feralas',1445:'Dustwallow Marsh',1446:'Tanaris',1447:'Azshara',1448:'Felwood',1449:"Un'Goro",1450:'Moonglade',1451:'Silithus',1452:'Winterspring',1454:'Orgrimmar',1456:'Thunder Bluff',1458:'Undercity',2482:'Mount Hyjal',2548:'Riverglades'};
const R={};
for(const z in DATA.rects){const[c,x0,x1,y0,y1]=DATA.rects[z],k=CONT[c];R[z]={x:k[0]+x0*k[2],y:k[1]+y0*k[3],w:(x1-x0)*k[2],h:(y1-y0)*k[3]}}
const CITY=new Set([1454,1456,1458]);
const proj=(z,x,y)=>[R[z].x+x*R[z].w,R[z].y+y*R[z].h];
const dist=(a,b)=>Math.hypot(a[0]-b[0],a[1]-b[1]);
/* zeppelin towers: Tirisfal, Durotar, Grom'gol */
const DOCK=[[1420,.615,.64],[1411,.50,.135],[1434,.315,.29]].map(d=>proj(...d));
const INN=proj(1458,.677,.378);

/* ---- the script: what happens when, and how fast ---- */
/* K: knots of [replay second, real second] */
function look(K,v,a,b){
  let lo=0,hi=K.length-1;
  if(v<=K[0][a])return K[0][b];
  if(v>=K[hi][a])return K[hi][b];
  while(hi-lo>1){const m=lo+hi>>1;if(K[m][a]<=v)lo=m;else hi=m}
  const p=K[lo],q=K[hi];
  return q[a]>p[a]?mix(p[b],q[b],(v-p[a])/(q[a]-p[a])):q[b];
}
function writer(t0){
  const K=[[0,t0]];let v=0;
  return{K,get u(){return v},
    go(a,b,speed){const n=Math.max(1,Math.ceil((b-a)/2)),d=(b-a)/n;for(let i=0;i<n;i++){v+=d/speed(a+d*(i+.5));K.push([v,a+d*(i+1)])}},
    hold(s,t){v+=s;K.push([v,t])}};
}
/* real seconds per replay second: fast far from a fight, easing down to it */
function pace(t,ev,fast,fight){
  let c=0;for(const e of ev){const d=t<e.t?(e.t-t)/130:(t-e.t)/40;if(d<1)c=Math.max(c,ease(1-d)**.6)}
  return Math.exp(mix(Math.log(fast),Math.log(Math.min(fast,fight)),c));
}

/* The trail as a person would draw it: milling about on one spot becomes one
   point, small wobbles go, corners are rounded. Times are kept. */
function clean(p,tol){
  if(p.length<3)return p;
  const a=[p[0]];for(const q of p.slice(1,-1))if(dist(q,a.at(-1))>=tol)a.push(q);else if(q[2]-a.at(-1)[2]>6&&a.length>1&&a.at(-1).still!==1){const s=[a.at(-1)[0],a.at(-1)[1],q[2]];s.still=1;a.push(s)}else if(a.at(-1).still)a.at(-1)[2]=q[2];
  a.push(p.at(-1));
  const keep=new Set([0,a.length-1]),todo=[[0,a.length-1]];
  while(todo.length){const[i,j]=todo.pop(),A=a[i],B=a[j],dx=B[0]-A[0],dy=B[1]-A[1],l=Math.hypot(dx,dy);let w=0,at=0;
    for(let k=i+1;k<j;k++){const e=l<1?dist(a[k],A):Math.abs((a[k][0]-A[0])*dy-(a[k][1]-A[1])*dx)/l;if(a[k].still){keep.add(k)}if(e>w){w=e;at=k}}
    if(w>tol*.8){keep.add(at);todo.push([i,at],[at,j])}}
  let b=a.filter((_,i)=>keep.has(i));
  for(let n=0;n<2;n++){const c=[b[0]];for(let i=1;i<b.length;i++){const A=b[i-1],B=b[i],cutAt=f=>[mix(A[0],B[0],f),mix(A[1],B[1],f),mix(A[2],B[2],f)];if(i>1)c.push(cutAt(.25));if(i<b.length-1)c.push(cutAt(.75))}c.push(b.at(-1));b=c}
  return b;
}
function world(stay,only){
  const d=DATA[opt('src')];
  let st=d.strokes.filter(s=>R[s.z]&&(!stay||s.z==only)).map(s=>({z:s.z,k:s.k,p:s.p.map(q=>[...proj(s.z,q[0],q[1]),q[2]])}));
  for(const s of st)if(!CITY.has(s.z))s.p=clean(s.p,s.k=='f'?30:16);
  const ev=d.events.filter(e=>!stay||e.z==only).map(e=>({...e,p:proj(e.z,e.x,e.y)}));
  if(!stay){
    /* open as you set out, not on an evening's shopping; end as you get home */
    const first=Math.max(0,st.findIndex(s=>s.p.length>4&&!CITY.has(s.z))-1),fin=st.findLastIndex(s=>s.p.length>4&&!CITY.has(s.z));st=st.slice(first,fin+2)}
  /* how you got from one stroke to the next */
  const toDock=q=>Math.min(...DOCK.map(k=>dist(k,q))),near=p=>Math.min(1e9,...p.map(toDock));
  const tower=(p,late)=>{let m=0,v=1e9;p.forEach((q,j)=>{const e=toDock(q);if(late?e<=v:e<v){v=e;m=j}});return m};
  const hops=[];
  for(let i=1;i<st.length;i++){
    const a=st[i-1],b=st[i],A=a.p.at(-1),B=b.p[0],gap=B[2]-A[2],D=dist(A,B);let kind=null;
    if(D>2500&&!stay){
      if(gap<45&&near(a.p)<700&&near(b.p)<700){kind='zeppelin';a.deck=[tower(a.p,true),a.p.length-1];b.deck=[0,tower(b.p,false)]}
      else kind=dist(B,INN)<60?'hearthstone':'teleport';
    }else if(b.k=='g'&&D>80)kind='spirit';
    else if(gap>240&&!CITY.has(b.z))kind='later';
    hops[i]={kind,A,B,gap,from:a.z,to:b.z};
  }
  const foot=st.filter(s=>s.k!='f'&&!CITY.has(s.z)).reduce((n,s)=>n+s.p.at(-1)[2]-s.p[0][2],0);
  const fast=clamp(foot/(stay?26:36),40,700),w=writer(st[0].p[0][2]),todo=[...ev];
  const LONG={zeppelin:3.4,hearthstone:2.2,teleport:2.2,spirit:.9,later:1.15},HOLD={kill:1.25,death:1.7,fall:.95};
  const fire=until=>{while(todo.length&&todo[0].t<=until){const e=todo.shift(),t=w.K.at(-1)[1];if(e.t>t)w.go(t,e.t,()=>60);e.u=w.u;w.hold(HOLD[e.kind],e.t)}};
  st.forEach((s,i)=>{
    const h=hops[i],t0=s.p[0][2],t1=s.p.at(-1)[2];
    if(h){fire(t0);h.u0=w.u;w.hold(h.kind?LONG[h.kind]:Math.min(.12,h.gap/300),t0);h.u1=w.u}
    const ride=s.deck&&[s.p[s.deck[0]][2],s.p[s.deck[1]][2]];
    const rest=!stay&&t0>ev.at(-1).t+240?3:1,speed=t=>pace(t,ev,ride&&t>=ride[0]&&t<=ride[1]?70:s.k=='f'?48*(rest>1?1.8:1):CITY.has(s.z)?1500:fast*rest,24);
    let t=t0;for(const e of ev)if(e.t>t0&&e.t<=t1){w.go(t,e.t,speed);fire(e.t);t=e.t}
    w.go(t,t1,speed);
  });
  fire(1e12);w.hold(2.8,w.K.at(-1)[1]);
  /* the score, the streak, and who you keep meeting */
  let k=0,dd=0,run=0,fell=0;const vs={};
  for(const e of ev){
    const v=e.n&&(vs[e.n]??={k:0,d:0,c:e.c});
    if(e.kind=='kill'){k++;run++;if(v)v.k++}
    if(e.kind=='death'){e.ended=run;dd++;run=0;if(v)v.d++}
    if(e.kind=='fall')e.nth=++fell;
    Object.assign(e,{k,d:dd,run,vs:v&&{...v}});
  }
  /* distance so far, on foot and by air */
  const gone={foot:[[0,0]],air:[[0,0]]};let a=0,b=0;
  for(const s of st)for(let i=1;i<s.p.length;i++){const D=dist(s.p[i-1],s.p[i]);if(D<600){if(s.k=='f'||aboard(s,i))b+=D;else if(s.k!='g')a+=D}gone.foot.push([s.p[i][2],a]);gone.air.push([s.p[i][2],b])}
  /* which zone's map is open: ones you only clip don't count */
  const maps=[];for(const s of st){const len=s.p.at(-1)[2]-s.p[0][2];if(len<60&&!stay&&!ev.some(e=>e.z==s.z))continue;if(maps.at(-1)?.z!=s.z)maps.push({z:s.z,t:s.p[0][2]})}
  const S={kind:'world',d,st,ev,K:w.K,maps,stay,only,hops:hops.filter(h=>h?.kind),gone,len:w.u};
  S.cam=film(S);return S;
}
const aboard=(s,i)=>!!s.deck&&i>s.deck[0]&&i<=s.deck[1];

/* where you are at replay second v */
function you(S,v){
  const t=look(S.K,v,0,1),h=S.hops.find(h=>v>=h.u0&&v<h.u1);
  if(h){const f=(v-h.u0)/(h.u1-h.u0),A=h.A,B=h.B;
    if(h.kind=='zeppelin'||h.kind=='spirit'){const e=ease(f);return{x:mix(A[0],B[0],e),y:mix(A[1],B[1],e),a:Math.atan2(B[1]-A[1],B[0]-A[0]),h,f,t}}
    const q=f<.5?A:B;return{x:q[0],y:q[1],a:-1.57,h,f,t}}
  let s=S.st[0];for(const q of S.st){if(q.p[0][2]>t)break;s=q}
  const p=s.p;let i=1;while(i<p.length&&p[i][2]<t)i++;
  if(i>=p.length){const q=p.at(-1),o=p.at(-2)||q;return{x:q[0],y:q[1],a:Math.atan2(q[1]-o[1],q[0]-o[0]),s,t,deck:aboard(s,p.length-1)}}
  const A=p[i-1],B=p[i],f=clamp((t-A[2])/Math.max(.01,B[2]-A[2]));
  return{x:mix(A[0],B[0],f),y:mix(A[1],B[1],f),a:Math.atan2(B[1]-A[1],B[0]-A[0]),s,t,deck:aboard(s,i)};
}

/* ---- the camera: planned over the whole replay, then smoothed in both
   directions, so it is already moving when things happen and never chases ---- */
const STEP=.05;
function blur(a,sec,cuts){
  const n=a.length,r=Math.round(sec*3/STEP),k=[];for(let i=-r;i<=r;i++)k.push(Math.exp(-.5*(i*STEP/sec)**2));
  return a.map((_,i)=>{let s=0,w=0;for(let j=-r;j<=r;j++){const q=i+j;if(q<0||q>=n||cuts[q]!=cuts[i])continue;s+=a[q]*k[j+r];w+=k[j+r]}return s/w});
}
function film(S){
  const n=Math.ceil(S.len/STEP)+2,P=[],cuts=[],X=[],Y=[],Z=[],F=[];
  const jumps=S.hops.filter(h=>h.kind=='hearthstone'||h.kind=='teleport').map(h=>(h.u0+h.u1)/2);
  for(let i=0;i<n;i++){P.push(you(S,i*STEP));cuts.push(jumps.filter(j=>i*STEP>=j).length)}
  /* fights close together are one shot */
  const shots=[];
  for(const e of S.ev){const a=e.u-2.3,b=e.u+(e.kind=='death'?2.3:1.9),l=shots.at(-1);if(l&&a-l.b<2&&dist(l.ev.at(-1).p,e.p)<700){l.b=b;l.ev.push(e)}else shots.push({a,b,ev:[e]})}
  for(const s of shots){const xs=s.ev.map(e=>e.p[0]),ys=s.ev.map(e=>e.p[1]),x0=Math.min(...xs),x1=Math.max(...xs),y0=Math.min(...ys),y1=Math.max(...ys);s.x=(x0+x1)/2;s.y=(y0+y1)/2;s.w=Math.max(x1-x0,(y1-y0)*1.5)*1.7+1150}
  for(let i=0;i<n;i++){
    const v=i*STEP,p=P[i];let x0=1e9,x1=-1e9,y0=1e9,y1=-1e9;
    /* frame where you've just been and where you're about to go */
    for(let j=Math.max(0,i-24);j<=Math.min(n-1,i+64);j+=2)if(cuts[j]==cuts[i]){const q=P[j];x0=Math.min(x0,q.x);x1=Math.max(x1,q.x);y0=Math.min(y0,q.y);y1=Math.max(y1,q.y)}
    const base=p.h?.kind=='zeppelin'?9000:p.s?.k=='f'||p.deck?6500:p.s&&CITY.has(p.s.z)?950:2600;
    let w=Math.max(x1-x0,(y1-y0)*1.5)*1.45+base,x=mix((x0+x1)/2,p.x,.35),y=mix((y0+y1)/2,p.y,.35);
    const s=shots.find(s=>v>=s.a&&v<=s.b);F.push(s?1:0);
    if(s){x=mix(s.x,p.x,.4);y=mix(s.y,p.y,.4);w=s.w}
    if(S.stay){const r=R[S.only];w=Math.min(w,r.w*.94);x=clamp(x,r.x+w/2,r.x+r.w-w/2);y=clamp(y,r.y+w/3,r.y+r.h-w/3)}
    X.push(x);Y.push(y);Z.push(Math.log(clamp(w,950,30000)));
  }
  let sx=blur(X,.7,cuts),sy=blur(Y,.7,cuts),sz=blur(Z,.9,cuts);
  /* take the edge off repeated swings in and out: lean towards the shot's own average */
  const calm=blur(Z,5,cuts);sz=sz.map((z,i)=>mix(z,Math.max(z,calm[i]),.35));
  /* never lose you from the frame */
  const need=sz.map((z,i)=>Math.max(z,Math.log(Math.max(1,Math.abs(P[i].x-sx[i])*2.7,Math.abs(P[i].y-sy[i])*4.2))));
  const wide=need.map((_,i)=>{let m=-9;for(let j=Math.max(0,i-8);j<=Math.min(n-1,i+8);j++)if(cuts[j]==cuts[i])m=Math.max(m,need[j]);return m});
  sz=blur(wide,.35,cuts);
  if(S.stay){const r=R[S.only];sz=blur(sz.map(z=>Math.min(z,Math.log(r.w*.97))),.3,cuts);
    sx=blur(sx.map((x,i)=>{const h=Math.exp(sz[i])/2;return clamp(x,r.x+h,r.x+r.w-h)}),.4,cuts);sy=blur(sy.map((y,i)=>{const h=Math.exp(sz[i])/3;return clamp(y,r.y+h,r.y+r.h-h)}),.4,cuts)}
  return{x:sx,y:sy,z:sz,f:blur(F,.28,cuts.map(()=>0)),cuts};
}
function shot(S,v){
  const c=S.cam,i=clamp(v/STEP,0,c.x.length-1.001),a=Math.floor(i),b=a+1,same=c.cuts[a]==c.cuts[b],f=same?i-a:0;
  let o={x:mix(c.x[a],c.x[b],f),y:mix(c.y[a],c.y[b],f),w:Math.exp(mix(c.z[a],c.z[b],f)),f:mix(c.f[a],c.f[b],i-a)};
  
  return o;
}

/* ---- Arathi: no path, so the battle is the story ---- */
function arathi(){
  const d=DATA.arathi,ev=d.events.map(e=>({...e})),gate=ev.find(e=>e.kind=='gates').t,fin=ev.find(e=>e.kind=='end');
  let lead=0;for(const q of d.score){const s=Math.sign(q[1]-q[2]);if(s&&lead&&s!=lead)ev.push({t:q[0],kind:'lead',side:s>0?'ALLIANCE':'HORDE'});if(s)lead=s}
  ev.sort((a,b)=>a.t-b.t);
  /* "has defended" and "has taken" in the same second are one moment */
  const big=ev.filter((e,i)=>e.kind=='death'||e.kind=='lead'||e.kind=='hold'&&!ev.some((o,j)=>j<i&&o.kind=='hold'&&o.base==e.base&&e.t-o.t<2));
  /* one steady speed, stopping only when you fall: stop and go read as fast forward */
  const w=writer(gate-3),speed=()=>18;let t=gate-3;
  for(const e of big){if(e.t>t){w.go(t,e.t,speed);t=e.t}e.u=w.u;if(e.kind=='death')w.hold(1.1,e.t)}
  w.go(t,fin.t,speed);fin.u=w.u;w.hold(4.5,fin.t);
  return{kind:'bg',ev,big,fin,K:w.K,gate,end:fin.t,fights:big.filter(e=>e.kind=='death'),len:w.u};
}

const now=()=>look(show.K,u,0,1),at=t=>look(show.K,t,1,0);
const mapAt=(t,S=show)=>S.maps.filter(m=>m.t<=t).at(-1)||S.maps[0];
