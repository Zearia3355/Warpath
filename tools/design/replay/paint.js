// The replay mock's drawing: the map, the impact effects, the statistics.
const cv=$('#map'),g=cv.getContext('2d');
const CLASS={HUNTER:'#abd473',PALADIN:'#f58cba',MAGE:'#69ccf0',DRUID:'#ff7d0a'},SIDE={ALLIANCE:'#3f7fe0',HORDE:'#d5332a'};
const clock=t=>new Date(t*1000).toLocaleTimeString('en-GB',{hour:'2-digit',minute:'2-digit'});
const mmss=s=>{s=Math.max(0,Math.round(s));return s>=3600?`${Math.floor(s/3600)}h ${String(Math.floor(s%3600/60)).padStart(2,'0')}m`:Math.floor(s/60)+':'+String(s%60).padStart(2,'0')};
const span=s=>s<5400?Math.round(s/60)+' minutes':(s/3600).toFixed(1).replace('.0','')+' hours';
const num=v=>Math.round(v).toLocaleString('en-US'),miles=y=>(y/1760).toFixed(1)+' miles';
const ORD=n=>['','Once','Twice','Three times','Four times'][n]||n+' times';

/* the game's own maps. The two continents are blended into one sea, once. */
const pics={};let far=null;const FS=.05,FW=57200,FH=24533;
const loaded=Promise.all(Object.entries(DATA.art).map(([z,src])=>new Promise(ok=>{const im=new Image();im.onload=()=>{pics[z]=im;ok()};im.src=src})));
const soft=(im,edge,l=edge,r=edge)=>{const c=document.createElement('canvas');c.width=W;c.height=H;const x=c.getContext('2d');x.drawImage(im,0,0,W,H);x.globalCompositeOperation='destination-in';
  for(const[v,a,b]of[[0,l,r],[1,edge,edge]]){const q=v?x.createLinearGradient(0,0,0,H):x.createLinearGradient(0,0,W,0);q.addColorStop(a*.35,'transparent');q.addColorStop(a,'#000');q.addColorStop(1-b,'#000');q.addColorStop(1-b*.35,'transparent');x.fillStyle=q;x.fillRect(0,0,W,H)}return c};
const art={};
loaded.then(()=>{far=document.createElement('canvas');far.width=FW*FS;far.height=FH*FS;const f=far.getContext('2d');f.fillStyle='#7d8580';f.fillRect(0,0,far.width,far.height);
  for(const[c,l,r]of[[1414,.06,.3],[1415,.3,.06]]){const[x,y,w,h]=CONT[c];f.drawImage(soft(pics[c],.06,l,r),x*FS,y*FS,w*FS,h*FS)}
  for(const z in pics)if(R[z])art[z]=soft(pics[z],CITY.has(+z)?.1:.085)});
const poi=new Image();poi.src=DATA.poi;
const POI={ST:36,GM:16,BS:26,LM:21,FA:31};
const PARENT={1458:1420,1454:1411,1456:1412};

/* ---- small things ---- */
function text(s,x,y,size,color,al='center',w=''){g.font=`${w} ${size}px Georgia,serif`;g.textAlign=al;g.lineJoin='round';g.lineWidth=size/5;g.strokeStyle='rgba(12,8,4,.85)';g.strokeText(s,x,y);g.fillStyle=color;g.fillText(s,x,y)}
function panel(x,y,w,h){g.fillStyle='rgba(14,10,6,.76)';g.beginPath();g.roundRect(x,y,w,h,5);g.fill();g.strokeStyle='rgba(160,124,62,.8)';g.lineWidth=1;g.stroke()}
const disc=(x,y,r,stops)=>{const q=g.createRadialGradient(x,y,0,x,y,Math.max(1,r));stops.forEach((c,i)=>q.addColorStop(i/(stops.length-1),c));g.fillStyle=q;g.beginPath();g.arc(x,y,Math.max(1,r),0,TAU);g.fill()};
function arrow(x,y,a,s,hot=0){if(hot)disc(x,y,s*(2+hot*.35),[`rgba(255,150,30,${.3+hot*.08})`,'rgba(255,90,10,0)']);
  g.save();g.translate(x,y);g.rotate(a);g.beginPath();g.moveTo(s,0);g.lineTo(-s*.75,s*.68);g.lineTo(-s*.35,0);g.lineTo(-s*.75,-s*.68);g.closePath();g.fillStyle='#ffd100';g.strokeStyle='#1d1206';g.lineWidth=2.5;g.stroke();g.fill();g.restore()}
function pin(kind,x,y,s){g.save();g.translate(x,y);g.scale(s/10,s/10);g.lineCap='round';
  const cross=(r,a,b,c)=>{for(const[col,w]of[['#1a0f06',a],[c,b]]){g.strokeStyle=col;g.lineWidth=w;g.beginPath();g.moveTo(-r,-r);g.lineTo(r,r);g.moveTo(r,-r);g.lineTo(-r,r);g.stroke()}};
  if(kind=='kill')cross(8,5,2.4,'#e9e2d0');else if(kind=='fall')cross(6,5,2.6,'#b5afa3');
  else{g.fillStyle='#f0e6d2';g.strokeStyle='#1a0f06';g.lineWidth=2;g.beginPath();g.arc(0,-2,8,0,TAU);g.rect(-4.5,4,9,6);g.stroke();g.fill();g.fillStyle='#1a0f06';g.beginPath();g.arc(-3,-2,2.1,0,TAU);g.arc(3,-2,2.1,0,TAU);g.fill()}g.restore()}
function zeppelin(x,y,left,s){g.save();g.translate(x,y+Math.sin(u*3)*3);g.scale(left?-s:s,s);g.lineWidth=2.4;g.strokeStyle='#1d1206';
  g.fillStyle='rgba(20,12,4,.25)';g.beginPath();g.ellipse(0,46,26,6,0,0,TAU);g.fill();
  g.fillStyle='#5d3d1c';g.beginPath();g.moveTo(-28,-4);g.lineTo(-45,-14);g.lineTo(-43,9);g.closePath();g.fill();g.stroke();
  g.fillStyle='#8d2a1c';g.beginPath();g.ellipse(0,0,34,15,0,0,TAU);g.fill();g.stroke();
  g.strokeStyle='#d9a63a';g.lineWidth=2;for(const a of[-16,0,16]){g.beginPath();g.ellipse(a,0,3,14*Math.sqrt(1-(a/34)**2),0,0,TAU);g.stroke()}
  g.strokeStyle='#1d1206';g.fillStyle='#5d3d1c';g.beginPath();g.moveTo(-14,14);g.lineTo(-11,22);g.moveTo(14,14);g.lineTo(11,22);g.stroke();g.beginPath();g.moveTo(-17,21);g.lineTo(18,21);g.lineTo(13,30);g.lineTo(-13,30);g.closePath();g.fill();g.stroke();g.restore()}
function wings(x,y,a,s){g.save();g.translate(x,y);g.rotate(a+Math.PI/2);const f=.75+.25*Math.sin(u*14);g.fillStyle='#ffd100';g.strokeStyle='#1d1206';g.lineWidth=2.2;
  for(const m of[-1,1]){g.beginPath();g.moveTo(0,-s*.3);g.quadraticCurveTo(m*s*1.1*f,-s*.9,m*s*1.9*f,s*.25);g.quadraticCurveTo(m*s*f,-s*.05,0,s*.45);g.closePath();g.stroke();g.fill()}
  g.beginPath();g.ellipse(0,0,s*.28,s*.85,0,0,TAU);g.stroke();g.fill();g.restore()}

/* ---- impact. a: seconds since it landed ---- */
/* words that land: big, then settle with a small bounce */
function slam(s,x,y,size,color,a,dur){if(!s||a<0||a>dur)return;g.font=`bold ${size}px Georgia,serif`;const from=Math.max(1.15,Math.min(2.6,W*.96/g.measureText(s).width)),k=a<.13?mix(from,.94,(a/.13)**2):a<.22?mix(.94,1,(a-.13)/.09):1;g.save();g.globalAlpha=clamp(a/.06)*ease((dur-a)*5);g.translate(x,y);g.scale(k,k);text(s,0,0,size,color,'center','bold');g.restore()}
function band(y,h,color,a,dur){if(a<0||a>dur)return;const w=ease(a*9)*W*.62,n=22;g.save();g.globalAlpha=.84*ease((dur-a)*5);g.fillStyle=color;g.beginPath();for(let i=0;i<=n;i++)g.lineTo(W/2-w+2*w*i/n,y+rnd(i)*9-4);for(let i=n;i>=0;i--)g.lineTo(W/2-w+2*w*i/n,y+h+rnd(i+50)*9-4);g.fill();g.restore()}
function splat(x,y,s,seed,color,al){g.save();g.globalAlpha=al;g.fillStyle=color;for(let i=0;i<13;i++){const a=rnd(seed+i)*TAU,core=i<4,d=core?s*.3*rnd(seed+i+20):s*(.5+rnd(seed+i+20)*1.25),q=core?s*(.42+.2*rnd(seed+i+40)):s*(.06+.16*rnd(seed+i+40));g.beginPath();g.ellipse(x+Math.cos(a)*d,y+Math.sin(a)*d,q,q*(core?.85:.55),a,0,TAU);g.fill()}g.restore()}
function slash(x,y,a,s,ang){if(a<0||a>.5)return;const f=clamp(a/.1);g.save();g.translate(x,y);g.rotate(ang);g.globalAlpha=1-clamp((a-.12)/.38);g.fillStyle='#fff';g.shadowColor='#ffcf5a';g.shadowBlur=22;g.beginPath();g.moveTo(-s,0);g.quadraticCurveTo(0,-s*.085,-s+2*s*f,0);g.quadraticCurveTo(0,s*.085,-s,0);g.fill();g.restore()}
function sparks(x,y,a,n,color,seed,reach){if(a<0||a>.8)return;g.save();g.globalAlpha=1-a/.8;g.strokeStyle=color;g.lineCap='round';for(let i=0;i<n;i++){const q=rnd(seed+i)*TAU,v=reach*(.35+rnd(seed+i+9)),r=v*(1-Math.exp(-a*6)),l=v*.22*(1-a/.8);g.lineWidth=1.5+rnd(i)*2.5;g.beginPath();g.moveTo(x+Math.cos(q)*r,y+Math.sin(q)*r+a*a*60);g.lineTo(x+Math.cos(q)*(r+l),y+Math.sin(q)*(r+l)+a*a*60);g.stroke()}g.restore()}
function ring(x,y,a,reach,color,dur=.7){if(a<0||a>dur)return;g.save();g.globalAlpha=1-a/dur;g.strokeStyle=color;g.lineWidth=10*(1-a/dur)+1;g.beginPath();g.arc(x,y,8+reach*(1-Math.exp(-a*6)),0,TAU);g.stroke();g.restore()}
function flash(color,o){if(o>0){g.save();g.globalAlpha=clamp(o);g.fillStyle=color;g.fillRect(0,0,W,H);g.restore()}}
function vignette(o,c='0,0,0'){if(o<=0)return;const r=g.createRadialGradient(W/2,H/2,H*.28,W/2,H/2,H*.86);r.addColorStop(0,`rgba(${c},0)`);r.addColorStop(1,`rgba(${c},${clamp(o)})`);g.fillStyle=r;g.fillRect(0,0,W,H)}
function grey(o){if(o<=0)return;g.save();g.globalCompositeOperation='saturation';g.globalAlpha=clamp(o);g.fillStyle='#808080';g.fillRect(0,0,W,H);g.restore();flash('#0b0d12',o*.22)}
function shake(a,s,f=34){if(a<0||a>1.2||!on('impact'))return[0,0,0];const o=s*Math.exp(-a*6.5);return[Math.sin(a*f*1.3+1)*o,Math.cos(a*f)*o,Math.sin(a*f*.9)*o*.0009]}
const drop=(a,from)=>!on('impact')?1:a<.1?mix(from,1,(a/.1)**2):1+.35*Math.exp(-(a-.1)*7)*Math.sin((a-.1)*26);
const bars=f=>{const h=44*ease(f);if(h>.5){g.fillStyle='#080604';g.fillRect(0,0,W,h);g.fillRect(0,H-h,W,h)}};
/* a number that just changed swells */
const seen={};const bump=(v,key,size)=>{const o=seen[key]??={v,u:-9};if(o.v!==v){o.v=v;o.u=u}const a=u-o.u;return size*(a>=0&&a<.5&&on('impact')?1+.7*Math.exp(-a*9):1)};

/* ---- the open world ---- */
function trail(S,t,X,Y,width,heat){
  const lw=clamp(2.6+1440/width,2.6,5.2);g.lineCap=g.lineJoin='round';
  for(const pass of[0,1])for(const s of S.st){
    if(s.p[0][2]>t)break;const p=s.p,fly=s.k=='f',ghost=s.k=='g';let i=1;
    while(i<p.length&&p[i-1][2]<=t){
      const deck=aboard(s,i);g.beginPath();g.moveTo(X(p[i-1][0]),Y(p[i-1][1]));
      const upTo=j=>{const A=p[j-1],B=p[j],f=B[2]>t?(t-A[2])/Math.max(.01,B[2]-A[2]):1;g.lineTo(X(mix(A[0],B[0],f)),Y(mix(A[1],B[1],f)))};
      if(fly||deck){
        while(i<p.length&&p[i-1][2]<=t&&aboard(s,i)==deck)upTo(i++);
        g.setLineDash([lw*2.6,lw*2.2]);g.lineWidth=lw*.8+(pass?0:3);g.strokeStyle=pass?(fly?'#4a78e0':'#e0b04a'):'#2c1a0c';g.stroke();g.setLineDash([]);
      }else{
        const fresh=ease(1-(u-at(p[i][2]))/3.2);upTo(i++);
        const w=mix(1.7,lw+2,fresh);g.lineWidth=w+(pass?0:mix(1.8,3.2,fresh));
        g.strokeStyle=pass?(ghost?(fresh>.05?'#d8ecf5':'#9fb1b3'):`rgb(${122+fresh*118|0},${30+fresh*(34+heat*14)|0},${20+fresh*4|0})`):ghost?'#46545a':`rgb(${70-fresh*30|0},${40-fresh*22|0},${20-fresh*10|0})`;g.stroke();
      }
    }
  }
}
function drawWorld(){
  const S=show,me=you(S,u),t=me.t,c=shot(S,u),fx=on('impact'),past=S.ev.filter(e=>e.u<=u),e0=past.at(-1),age=e0?u-e0.u:99,m=mapAt(t);
  const push=e0&&age<1.6&&fx?1+.05*ease(age/1.6)*ease((1.6-age)*3):1,k=W/c.w*push,X=x=>(x-c.x)*k+W/2,Y=y=>(y-c.y)*k+H/2;
  const sh=e0?shake(age,e0.kind=='kill'?13+Math.min(5,e0.run)*2.5:e0.kind=='death'?24:9,e0.kind=='death'?22:36):[0,0,0];
  g.save();g.translate(W/2+sh[0],H/2+sh[1]);g.rotate(sh[2]);g.translate(-W/2,-H/2);
  /* the ground */
  g.fillStyle='#7f8b82';g.fillRect(-60,-60,W+120,H+120);if(far)g.drawImage(far,X(0),Y(0),FW*k,FH*k);
  /* the zone you're in, over its continent; the last one lets go as it arrives */
  const mi=S.maps.indexOf(m),came=ease((u-at(m.t))/.7),show_=(z,o)=>{if(!art[z]||o<=.01)return;const r=R[z];if(PARENT[z]){const q=R[PARENT[z]];if(art[PARENT[z]]){g.globalAlpha=o;g.drawImage(art[PARENT[z]],X(q.x),Y(q.y),q.w*k,q.h*k)}}g.globalAlpha=o;g.drawImage(art[z],X(r.x),Y(r.y),r.w*k,r.h*k);g.globalAlpha=1},close=ease((21000-c.w)/9000);
  if(mi>0&&came<1)show_(S.maps[mi-1].z,close);show_(m.z,close*(mi>0?came:1));
  if(fx)for(const e of past)if(e.kind!='fall')splat(X(e.p[0]),Y(e.p[1]),(e.kind=='kill'?22:30)*clamp((u-e.u)/.07),e.t%997,e.kind=='kill'?'#7c0f0a':'#3c0806',mix(.8,.42,ease((u-e.u)/3)));
  const heat=fx&&e0?e0.run:0;trail(S,t,X,Y,c.w,heat);
  /* crossings stay on the map */
  for(const h of S.hops)if(h.kind=='zeppelin'&&u>=h.u0){const f=ease((u-h.u0)/(h.u1-h.u0));for(const[w,col]of[[6,'#2c1a0c'],[3,'#e0b04a']]){g.setLineDash([9,8]);g.lineWidth=w;g.strokeStyle=col;g.beginPath();g.moveTo(X(h.A[0]),Y(h.A[1]));g.lineTo(X(mix(h.A[0],h.B[0],f)),Y(mix(h.A[1],h.B[1],f)));g.stroke()}g.setLineDash([])}
  for(const e of past){const a=u-e.u;g.globalAlpha=fx?clamp(a/.05):1;pin(e.kind,X(e.p[0]),Y(e.p[1]),(e==e0&&age<2?15:11)*drop(a,5));g.globalAlpha=1}
  /* you */
  const px=X(me.x),py=Y(me.y),port=me.h&&(me.h.kind=='hearthstone'||me.h.kind=='teleport');
  if(me.h?.kind=='zeppelin'||me.deck)zeppelin(px,py-20,Math.cos(me.a)<0,me.deck?.75:1.15);
  else if(me.s?.k=='f')wings(px,py,me.a,13);
  else if(me.h?.kind=='spirit')disc(px,py,26,['#eaf6ff','rgba(160,210,240,0)']);
  else if(!(e0&&e0.kind!='kill'&&age<.9)&&!(port&&Math.abs(me.f-.5)<.12)){g.globalAlpha=me.s?.k=='g'?.6:1;arrow(px,py,me.a,12,Math.min(6,heat));g.globalAlpha=1}
  if(e0&&fx&&age<1.2){const x=X(e0.p[0]),y=Y(e0.p[1]),q=e0.t%91;
    if(e0.kind=='kill'){slash(x,y,age,250+e0.run*18,-.62);slash(x,y,age-.09,250+e0.run*18,.7);ring(x,y,age,150+e0.run*22,'#ffd100');sparks(x,y,age,18+e0.run*5,'#ffcf5a',q,190)}
    else if(e0.kind=='death'){ring(x,y,age,260,'#c01812',.9);ring(x,y,age-.12,180,'#5d0a07',.9);sparks(x,y,age,20,'#a3150f',q,170)}
    else{ring(x,y,age,90,'#d9d2c2');sparks(x,y,age,12,'#b9a583',q,90)}}
  g.restore();
  /* colour drains when you die, and comes back when you do */
  if(fx){let drain=0;
    if(e0&&e0.kind!='kill'){const back=S.st.find(s=>s.k!='g'&&s.p[0][2]>e0.t+3),until=back?Math.min(at(back.p[0][2]),e0.u+5.5):e0.u+2.6;drain=ease(age/.18)*ease((until-u)/.5+.02)*(e0.kind=='fall'?.75:1)}
    grey(drain);vignette(drain*.75);vignette(c.f*.45);if(heat>=3&&!drain)vignette(.16+.07*Math.min(4,heat-2)+.05*Math.sin(u*5),'190,70,0');
    if(e0)flash(e0.kind=='death'?'#b3120c':'#fff4d0',({kill:.85,death:.9,fall:.5})[e0.kind]-age*(e0.kind=='kill'?9:5))}
  bars(c.f);hopCard(me,X,Y);roll(S,c.f);
  if(e0)say(e0,age);
  const zu=u-at(m.t);if(zu<2&&zu>=0&&u<S.len-2.6&&(!e0||age>1.8)&&(!me.h||me.h.kind=='spirit')&&!S.stay){g.globalAlpha=ease(zu*4)*ease((2-zu)*2);text(NAMES[m.z],W/2,92,40,'#ffd100');g.globalAlpha=1}
  stats(S,t,e0,c.f);
  const a=u-S.len+2.5;if(a>0&&S.ev.length)endCard(S,a);
  $('#clock').textContent=clock(t);
}
function say(e,a){const vs=e.vs,y=H-112;
  if(e.kind=='kill'){const again=vs&&vs.k>1;band(y-44,62,again?'#6d1208':e.run>=5?'#8a4a05':'#3d0d08',a,1.75);
    slam((e.n||'An enemy').toUpperCase()+(again?' AGAIN':' FALLS'),W/2,y+2,44,CLASS[e.c]||'#fff',a,1.75);
    slam(again?`${ORD(vs.k)} tonight`:e.tag=='first'?'First blood on this player':'',W/2,y+36,20,'#ffd98a',a-.16,1.55);
    if(e.run>1)slam(`${e.run} IN A ROW`,W/2,150,30+e.run*4,e.run>=5?'#ff9a1f':'#ffd100',a-.3,1.35)}
  else if(e.kind=='death'){const back=vs&&vs.k>0,over=e.ended>2?`your streak of ${e.ended} is over`:'';band(y-44,62,'#000',a,2.2);
    slam(back?`${e.n.toUpperCase()} STRIKES BACK`:e.n?`${e.n.toUpperCase()} ENDS YOU`:'YOU FALL',W/2,y+2,44,'#ff4a3a',a,2.2);
    slam(back?`You lead ${vs.k} to ${vs.d}`+(over?`, but ${over}`:''):over&&over[0].toUpperCase()+over.slice(1),W/2,y+36,20,'#ffb3a8',a-.2,1.95)}
  else{band(y-40,54,'#2b2620',a,1.5);slam(['','A LONG WAY DOWN','GRAVITY AGAIN','GRAVITY WINS, THREE NIL'][e.nth]||'GRAVITY WINS',W/2,y,38,'#e2dccf',a,1.5);slam('A fall. Not counted.',W/2,y+32,18,'#c9c0ae',a-.15,1.35)}}
function hopCard(me,X,Y){const h=me.h;if(!h||h.kind=='spirit')return;const a=u-h.u0,D=h.u1-h.u0,f=a/D;
  const card=(big,small)=>{g.globalAlpha=ease(a*5)*ease((D-a)*4);text(big,W/2,H-92,30,'#ffd100','center','bold');if(small)text(small,W/2,H-60,19,'#efe2c2');g.globalAlpha=1},trip=`${NAMES[h.from]} to ${NAMES[h.to]}`;
  if(h.kind=='zeppelin')return card('BY ZEPPELIN',trip);
  if(h.kind=='later')return card(`${span(h.gap).toUpperCase()} LATER`);
  /* an eye of light closes on you, and opens somewhere else */
  const[c,white,name]=h.kind=='hearthstone'?['120,255,190','#c9ffe6','HEARTHSTONE']:['190,130,255','#ead6ff','TELEPORTED'],x=X(me.x),y=Y(me.y),o=f<.5?ease(f/.46):ease((1-f)/.42);
  g.save();g.fillStyle=`rgba(6,5,10,${.94*ease(o*1.6)})`;g.beginPath();g.rect(0,0,W,H);g.arc(x,y,mix(760,6,o),0,TAU,true);g.fill();
  g.globalCompositeOperation='lighter';g.fillStyle=`rgba(${c},${.65*o})`;for(let i=0;i<26;i++){const q=rnd(i)*TAU+u*(3+rnd(i+5)*4),v=(16+rnd(i+7)*70)*(1.1-o*.7);g.beginPath();g.arc(x+Math.cos(q)*v,y+Math.sin(q)*v*.55-o*rnd(i+3)*46,1.6+rnd(i+9)*2.6,0,TAU);g.fill()}g.restore();
  flash(white,1-Math.abs(f-.5)*14);card(name,trip)}
function stats(S,t,e0,f){
  const x=14,y=14+33*ease(f),life=S.ev.filter(e=>e.kind!='kill'&&e.u<=u).at(-1),rows=[['This life',mmss(t-(life?life.t:S.st[0].p[0][2]))],['On foot',miles(look(S.gone.foot,t,0,1))],['By air',miles(look(S.gone.air,t,0,1))]];
  panel(x,y,196,106+rows.length*20);const{k=0,d=0,run=0}=e0||{};
  for(const[v,n,c,q]of[[k,'slain','#ffd100',50],[d,'fallen','#ff6a5c',146]]){text(String(v),x+q,y+42,bump(v,n,34),c,'center','bold');text(n,x+q,y+60,13,'#d9c79d')}
  for(let i=0;i<8;i++){const lit=i<run;g.globalAlpha=lit?1:.28;pin('kill',x+21+i*22,y+82,lit?7.5:6);g.globalAlpha=1}
  rows.forEach(([n,v],i)=>{text(n,x+12,y+112+i*20,14,'#d9c79d','left');text(v,x+184,y+112+i*20,14,'#fff','right')})}
/* everyone you've killed or been killed by so far: newest first, one line each */
const ROWS=8;
function names(S,upTo){const m=new Map();for(const e of S.ev){if(e.u>upTo||e.kind=='fall')continue;const key=e.n||'?',v=m.get(key)||{n:e.n||'Unnamed',c:e.c,k:0,d:0};m.delete(key);v[e.kind=='kill'?'k':'d']++;v.u=e.u;m.set(key,v)}return[...m.values()].reverse()}
function roll(S,f){const l=names(S,u);if(!l.length)return;const w=212,x=W-w-14,y=14+33*ease(f),more=l.length-ROWS,n=Math.min(l.length,ROWS),grow=ease((u-l[0].u)/.35);
  panel(x,y,w,38+n*23+(more>0?22:0));pin('kill',x+w-62,y+17,6);pin('death',x+w-24,y+16,6.5);text('Names',x+12,y+22,15,'#ffd100','left');
  l.slice(0,ROWS).forEach((v,i)=>{const q=y+46+i*23,a=u-v.u,hot=i==0&&on('impact')?1+.5*Math.exp(-a*6):1;if(i==0){g.fillStyle=`rgba(255,190,60,${.34*Math.exp(-a*1.4)})`;g.fillRect(x+3,q-16,w-6,22);g.globalAlpha=grow}
    let s=v.n;g.font=`bold ${15*hot}px Georgia,serif`;while(s.length>3&&g.measureText(s).width>w-92)s=s.slice(0,-1);if(s!=v.n)s+='…';text(s,x+12,q,15*hot,CLASS[v.c]||'#cfc6b4','left','bold');
    if(v.k)text(String(v.k),x+w-62,q,15*(v.k>1?hot:1),'#ffd100','center','bold');if(v.d)text(String(v.d),x+w-24,q,15,'#ff6a5c','center','bold');g.globalAlpha=1});
  if(more>0)text(`and ${more} more`,x+12,y+44+n*23+2,14,'#d9c79d','left')}
function endCard(S,a){
  const L=S.ev.at(-1),best=Math.max(0,...S.ev.map(e=>e.run)),rival=S.ev.filter(e=>e.vs&&e.vs.k+e.vs.d>1).at(-1);flash('#080503',ease(a*3)*.74);
  slam(S.stay?`${NAMES[S.only]}, ${S.d.title}`:`The campaign of ${S.d.title}`,W/2,H/2-50,36,'#ffd100',a-.15,99);
  slam(`${L.k} slain`,W/2-130,H/2+14,42,'#ffd100',a-.45,99);slam(`${L.d} fallen`,W/2+130,H/2+14,42,'#ff6a5c',a-.65,99);
  slam([best>1?`Best streak ${best}`:'',rival?`${rival.n} ${rival.vs.k} to ${rival.vs.d}`:'',miles(S.gone.foot.at(-1)[1])+' on foot'].filter(Boolean).join('     '),W/2,H/2+66,20,'#efe2c2',a-.9,99);
  /* the whole roll, as many as fit */
  const l=names(S,1e9).filter(v=>v.k&&v.n!='Unnamed').sort((p,q)=>q.k-p.k),s=l.slice(0,12).map(v=>v.n+(v.k>1?` ×${v.k}`:'')),lines=[s.slice(0,6).join('   '),s.slice(6).join('   ')];if(l.length>12)lines[1]+=`   and ${l.length-12} more`;
  lines.forEach((t,i)=>slam(t,W/2,H/2+112+i*28,17,'#d9c79d',a-1.2,99))}

/* ---- Arathi ---- */
function drawBG(){
  const S=show,d=DATA.arathi,t=now(),fx=on('impact'),pos={"Defiler's Den":[d.den[0]*W,d.den[1]*H]},st={},when=e=>e.u??at(e.t);
  for(const k in d.bases){const[n,x,y]=d.bases[k];pos[n]=[x*W,y*H];st[k]={}}
  const b0=S.big.filter(e=>e.u<=u).at(-1),age=b0?u-b0.u:99;
  for(const e of S.ev)if(e.base&&when(e)<=u){const b=st[e.base];if(e.kind=='contest'){b.by=e.side;b.at=e.t}else{if(b.own!=e.side||b.by)b.since=when(e);b.own=e.side;b.by=null}}
  const been=d.place.filter(p=>p[0]<=t),cur=been.at(-1),from=been.filter(p=>pos[p[1]]).at(-1),to=d.place.find(p=>p[0]>t&&pos[p[1]]);
  let a=pos[from?.[1]]||pos["Defiler's Den"],ang=-1.57,moving=false;
  if(cur&&!pos[cur[1]]&&to){const b=pos[to[1]],f=ease((t-cur[0])/Math.max(1,to[0]-cur[0]));moving=from&&to[1]!=from[1];if(moving)ang=Math.atan2(b[1]-a[1],b[0]-a[0]);a=[mix(a[0],b[0],f),mix(a[1],b[1],f)]}
  const mx=a[0]+36,my=a[1]-14,hits=d.gains.filter(q=>q[1]=='honour'&&q[2]<20&&q[0]<=t),hit=hits.at(-1),hAge=hit?u-at(hit[0]):99;
  g.fillStyle='#a98d5c';g.fillRect(0,0,W,H);
  g.save();
  if(pics[1461])g.drawImage(pics[1461],0,0,W,H);
  /* the ground takes the colour of whoever holds it */
  for(const k in st)if(st[k].own){const[x,y]=pos[d.bases[k][0]],c=st[k].own=='HORDE'?'190,30,20':'40,95,200';disc(x,y,105*ease((u-st[k].since)*1.1),[`rgba(${c},.5)`,`rgba(${c},0)`])}
  for(const k in st){const b=st[k],n=d.bases[k][0],[x,y]=pos[n],ag=b.since!=null?u-b.since:99;
    if(b.by){const f=clamp((t-b.at)/60),r=31*(1+.07*Math.sin(u*(8+10*f)));for(const[c,lw,q]of[['rgba(20,12,5,.6)',8,1],[SIDE[b.by],5,f]]){g.strokeStyle=c;g.lineWidth=lw;g.beginPath();g.arc(x,y,r,-1.571,-1.571+TAU*q);g.stroke()}}
    /* the game's own landmark icons: five a base (neutral, Alliance contesting, Alliance, Horde contesting, Horde) */
    const i=POI[k]+(b.by?(b.by=='HORDE'?3:1):b.own?(b.own=='HORDE'?4:2):0),f=44*(ag<.5?1+.25*Math.exp(-ag*8):1);if(poi.complete){g.imageSmoothingQuality='high';g.drawImage(poi,i%14*18,Math.floor(i/14)*18,18,18,x-f/2,y-f/2,f,f)}text(n,x,y+54,16,'#efe2c2');
    if(fx&&b.own&&ag<1)ring(x,y,ag,95,SIDE[b.own],.9)}
  let fallen=0;for(const e of S.fights)if(e.u<=u){fallen++;const last=d.place.filter(p=>p[0]<=e.t&&pos[p[1]]).at(-1),p=pos[e.at]||pos[last[1]],x=p[0]-38,y=p[1]-16,ag=u-e.u;e.where=(e.at?'At the ':'Near the ')+(e.at||last[1]);if(fx)splat(x,y,24*clamp(ag/.07),e.t,'#5d0a07',.6);pin('death',x,y,12*drop(ag,5));if(fx)ring(x,y,ag,220,'#c01812',.9)}
  const up=b0?.kind=='death'?d.gains.find(q=>q[1]=='up'&&q[0]>b0.t):null,drain=b0?.kind=='death'?ease(age/.18)*ease((Math.max(up?at(up[0]):0,b0.u+1.9)-u)/.5):0;
  const fighting=d.fights.some(f=>t>=f[0]&&t<=f[1]);if(fighting){g.strokeStyle=`rgba(255,120,40,${.55+.35*Math.sin(u*9)})`;g.lineWidth=3;g.beginPath();g.arc(mx,my,20,0,TAU);g.stroke()}
  g.globalAlpha=drain>.2?.35:moving?.65:1;arrow(mx,my,ang,12,fx&&fighting?3:0);g.globalAlpha=1;
  /* kills close together are one running count, not a flurry */
  let burst=0;for(let i=hits.length-1,p=u;i>=0&&p-at(hits[i][0])<1.8;i--){burst++;p=at(hits[i][0])}if(burst){g.globalAlpha=clamp((1.8-hAge)*2);text('Honorable kill'+(burst>1?' ×'+burst:''),mx+24,my+5,16,'#ffd100','left','bold');g.globalAlpha=1}
  for(const q of d.gains){const ag=u-at(q[0]),rep=q[1]=='rep';if((rep||q[2]>=20)&&ag>=0&&ag<1.2){g.globalAlpha=1-ag/1.2;text(`+${q[2]} ${rep?'reputation':'honor'}`,mx+24,my-(rep?38:20)-ag*30,18,rep?'#8fe07a':'#ffd100','left','bold');g.globalAlpha=1}}
  g.restore();
  if(fx){grey(drain);vignette(drain*.75);if(b0?.kind=='death')flash('#b3120c',.7-age*4)}
  bgNumbers(S,d,t,hits.length,fallen,st);
  if(b0){const y=H-108,c=b0.side=='HORDE'?'#5d0f0a':'#12305f';
    if(b0.kind=='death'){band(y-44,62,'#000',age,2.1);slam('YOU FALL',W/2,y+2,46,'#ff4a3a',age,2.1);slam(b0.where,W/2,y+36,20,'#ffb3a8',age-.2,1.8)}
    else if(b0.kind=='lead'){band(y-44,62,c,age,1.9);slam(`THE ${b0.side} TAKES THE LEAD`,W/2,y+2,42,'#fff',age,1.9)}
    }
  /* the battle's own words, quietly, newest lowest */
  {const l=S.ev.filter(e=>e.text&&e.kind!='end'&&at(e.t)<=u&&u-at(e.t)<4).slice(-3);if(!(b0?.kind=='death'&&age<2.1))l.forEach((e,i)=>{const a=u-at(e.t);g.globalAlpha=ease(a*5)*ease((4-a)*1.5);text(e.text,W/2,H-34-(l.length-1-i)*27,e.kind=='hold'?21:17,e.side=='HORDE'?'#ff9b90':e.side=='ALLIANCE'?'#a9ccff':'#ffd100','center',e.kind=='hold'?'bold':'');g.globalAlpha=1})}
  const ea=u-S.fin.u;if(ea>0){flash('#080503',ease(ea*2)*.76);slam('THE ALLIANCE WINS',W/2,H/2-74,52,'#9cc2ff',ea-.15,99);slam('2000 to 1740 in 26 minutes',W/2,H/2-30,22,'#efe2c2',ea-.5,99);
    [['34','honorable kills','#ffd100'],['1','killing blow','#ffd100'],['2','deaths','#ff6a5c'],['23,265','damage','#ffb35c'],['6,953','healing','#8fe07a']].forEach(([v,n,c],i)=>{slam(v,130+i*186,H/2+40,40,c,ea-.8-i*.2,99);slam(n,130+i*186,H/2+68,16,'#d9c79d',ea-.85-i*.2,99)});slam('533 honor     80 reputation',W/2,H/2+118,20,'#efe2c2',ea-2,99)}
  $('#clock').textContent=mmss(t-S.gate);
}
function bgNumbers(S,d,t,kills,fallen,st){
  const s=d.score.filter(s=>s[0]<=t).at(-1)||[0,0,0],nx=d.score.find(s=>s[0]>t),f=nx?clamp((t-s[0])/(nx[0]-s[0])):0,A=nx?mix(s[1],nx[1],f):s[1],Ho=nx?mix(s[2],nx[2],f):s[2];
  panel(W/2-250,12,500,56);for(const[v,x,c,n,l]of[[A,W/2-236,'#3f7fe0','Alliance','#9cc2ff'],[Ho,W/2+10,'#d5332a','Horde','#ff9b90']]){g.fillStyle='#17110b';g.fillRect(x,42,226,14);g.fillStyle=c;g.fillRect(x,42,226*v/2000,14);text(`${n} ${Math.round(v)}`,x,34,16,l,'left')}
  const sum=k=>d.gains.filter(q=>q[0]<=t&&q[1]==k).reduce((n,q)=>n+q[2],0),fought=x=>d.fights.reduce((n,f)=>n+clamp(x-f[0],0,f[1]-f[0]),0),share=fought(t)/fought(1e9);
  let dead=0,since=null;for(const q of d.gains){if(q[0]>t)break;if(q[1]=='dead')since=q[0];if(q[1]=='up'&&since!=null){dead+=q[0]-since;since=null}}if(since!=null)dead+=t-since;
  const rows=(x,y,w,title,list)=>{panel(x,y,w,34+list.length*23);text(title,x+12,y+22,15,'#ffd100','left');list.forEach(([n,v,c,still],i)=>{text(n,x+12,y+46+i*23,14,'#d9c79d','left');text(v,x+w-12,y+46+i*23,still?15:bump(v,n,15),c||'#fff','right')})};
  rows(14,84,212,'Your match',[['Honorable kills',num(kills)],['Honor',num(sum('honour'))],['Reputation','+'+sum('rep'),'#8fe07a'],['Damage',num(d.own.damageDone*share),'#ffb35c',1],['Healing',num(d.own.healingDone*share),'#8fe07a',1],['Damage taken','–','#ff8a7c',1],['Fallen',String(fallen),'#ff8a7c'],['In fights',mmss(fought(t)),0,1],['Dead',mmss(dead),0,1]]);
  const own=x=>Object.values(st).filter(b=>b.own==x).length,ago=d.score.filter(q=>q[0]<=t-90).at(-1)||[0,0,0],sp=Math.max(1,t-ago[0]),eta=(v,i)=>v>ago[i]?(2000-v)/((v-ago[i])/sp):1e9,ea=eta(A,1),eh=eta(Ho,2);
  const takes={};for(const e of S.ev)if(e.t<=t&&e.text){const q=e.text.match(/^(.+?) (claims|has assaulted|has defended) /);if(q)takes[q[1]]=(takes[q[1]]||0)+1}const top=Object.entries(takes).sort((a,b)=>b[1]-a[1])[0];
  rows(W-250,84,236,'The battle',[['Bases held',`${own('ALLIANCE')} to ${own('HORDE')}`],['Lead',Math.round(A)==Math.round(Ho)?'even':`${A>Ho?'Alliance':'Horde'} ${num(Math.abs(A-Ho))}`,A>Ho?'#9cc2ff':'#ff9b90',1],['On course',t<S.gate+150?'too early':ea<eh?`Alliance, ${mmss(ea)}`:`Horde, ${mmss(eh)}`,ea<eh?'#9cc2ff':'#ff9b90',1],['Most flags',top&&top[1]>1?`${top[0].split(' ')[0]}, ${top[1]}`:'nobody yet']]);
  const x=W-250,y=218,w=236;panel(x,y,w,100);text('Lead over time',x+12,y+20,14,'#d9c79d','left');const mid=y+62,X=q=>x+10+(w-20)*clamp((q-S.gate)/(S.end-S.gate)),most=Math.max(...d.score.map(q=>Math.abs(q[1]-q[2])));
  g.fillStyle='rgba(220,200,150,.35)';g.fillRect(x+10,mid,w-20,1);let p=null;for(const q of d.score){if(q[0]>t)break;if(p){const v=(q[1]-q[2])/most*32;g.fillStyle=v>=0?'#3f7fe0':'#d5332a';g.fillRect(X(p[0]),v>=0?mid-v:mid,X(q[0])-X(p[0])+.6,Math.abs(v))}p=q}
  for(const e of S.fights)if(e.u<=u){g.fillStyle='#fff';g.fillRect(X(e.t)-1,mid-34,2,68)}
}
