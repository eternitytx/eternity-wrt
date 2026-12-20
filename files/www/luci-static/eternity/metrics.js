(() => {
'use strict';
const page=document.body.dataset.page||'', home=page==='admin-status-overview'||(!page&&/\/luci\/(admin\/?)?$/.test(location.pathname));
const guard=page==='admin-services-passwall_guardian', ad=page==='admin-services-adguardhome', pw=page==='admin-services-passwall-settings';
if(!home&&!guard&&!ad&&!pw)return;
const zh=document.body.className.includes('lang_zh'),T=(a,b)=>zh?a:b;
const el=(tag,cls,text)=>{const x=document.createElement(tag);if(cls)x.className=cls;if(text!=null)x.textContent=text;return x};
const time=x=>new Date(x*1000).toLocaleTimeString(zh?'zh-CN':'en-GB',{hour12:false});
const number=x=>x.toLocaleString();
const panel=(title,kind)=>{
 const box=el('section','em-box em-'+kind),head=el('div','em-head'),main=el('div','em-main');
 head.append(el('h3','',title));box.append(head,main);
 main.textContent=T('读取中…','Loading…');
 return {box,head,main};
};
function repeat(box,ms,fn){
 let busy=false,again=false;
 async function run(){
  if(busy){again=true;return}
  if(!box.isConnected||document.hidden||document.querySelector('#indicators [data-indicator="poll-status"]')?.dataset.style==='inactive')return;
  busy=true;
  try{await fn()}catch{box.querySelector('.em-main').textContent=T('暂时无法读取，稍后自动重试','Unavailable. Retrying automatically.')}
  finally{busy=false;if(again){again=false;run()}}
 }
 setInterval(run,ms);document.addEventListener('visibilitychange',run);window.addEventListener('focus',run);
 return run;
}
async function read(kind,id=''){
 const abort=new AbortController(),timer=setTimeout(()=>abort.abort(),6000);
 try{
  const r=await fetch(L.url('admin','status','etmetrics')+'?'+new URLSearchParams({kind,id}),{cache:'no-store',mode:'same-origin',signal:abort.signal});
  if(!r.ok)throw Error();return await r.json();
 }finally{clearTimeout(timer)}
}
function plot(lines,max,slots){
 const svg=document.createElementNS('http://www.w3.org/2000/svg','svg');
 svg.setAttribute('viewBox','0 0 500 88');svg.setAttribute('preserveAspectRatio','none');
 svg.classList.add('em-plot');svg.setAttribute('aria-hidden','true');
 function path(d,c){
  const p=document.createElementNS(svg.namespaceURI,'path');
  p.setAttribute('d',d);p.setAttribute('class',c);svg.append(p);
 }
 for(let y of [6,44,82])path('M0 '+y+'H500','grid');
 lines.forEach((values,i)=>{
  let d='';
  values.forEach((v,j)=>{
   if(v==null)return;
   const x=2+496*(slots-values.length+j)/Math.max(1,slots-1),y=82-76*v/max;
   d+=(j&&values[j-1]!=null?'L':'M')+x.toFixed(2)+' '+y.toFixed(2)+'h.1';
  });
  path(d,'line series'+i);
 });
 return svg;
}
function spread(a,b,cls='em-scale'){
 const d=el('div',cls);d.append(el('span','',a),el('span','',b));return d;
}
function speed(v){
 const units=['B/s','KB/s','MB/s','GB/s'];let n=0;
 while(v>=1024&&n<3){n++;v/=1024}
 return v.toFixed(n&&v<100?1:0)+' '+units[n];
}
function traffic(){
 const {box,head,main}=panel(T('实时流量','Live traffic'),'traffic');
 const select=el('select');select.setAttribute('aria-label',T('流量接口','Network interface'));head.append(select);
 let fetchStats;
 const update=repeat(box,3000,async()=>{
  if(!fetchStats){
   const rpc=await L.require('rpc');
   const list=await rpc.declare({object:'network.interface',method:'dump',expect:{interface:[]}})();
   const devices=new Set();
   for(const row of list.sort((a,b)=>Number(b.interface==='wan')-Number(a.interface==='wan'))){
    const dev=row.l3_device;
    if(!dev||dev==='lo'||devices.has(dev))continue;
    devices.add(dev);select.add(new Option(row.interface.toUpperCase()+' · '+dev,dev));
   }
   if(!select.length)throw Error();
   try{const last=sessionStorage.getItem('et.iface');if(devices.has(last))select.value=last}catch{}
   fetchStats=rpc.declare({object:'luci',method:'getRealtimeStats',params:['mode','device'],expect:{result:[]}});
  }
  const dev=select.value,rows=await fetchStats('interface',dev);
  if(dev!==select.value)return;
  const rx=[],tx=[],last=rows.at(-1)?.[0];
  for(let i=1;i<rows.length;i++){
   const a=rows[i-1],b=rows[i],dt=b[0]-a[0];
   if(!dt||dt<0||last-b[0]>=60)continue;
   for(let t=Math.max(a[0]+1,last-59);t<b[0];t++){rx.push(null);tx.push(null)}
   for(const [arr,k] of [[rx,1],[tx,3]])arr.push(dt>5||b[k]<a[k]?null:(b[k]-a[k])/dt);
  }
  if(!rx.length||rx.at(-1)==null||tx.at(-1)==null){main.textContent=T('等待接口采样…','Waiting for traffic samples…');return}
  const max=Math.max(0,...rx,...tx),wan=select.selectedOptions[0].text.startsWith('WAN ');
  main.replaceChildren(spread((wan?T('下载 ','Down '):T('接收 ','RX '))+speed(rx.at(-1)),(wan?T('上传 ','Up '):T('发送 ','TX '))+speed(tx.at(-1)),'em-rates'),
   plot([rx.slice(-60),tx.slice(-60)],max||1,60),spread(T('最近 60 秒','Last 60 s'),T('峰值 ','Peak ')+speed(max)));
 });
 select.onchange=()=>{try{sessionStorage.setItem('et.iface',select.value)}catch{}main.textContent='…';update()};
 return {box,update};
}
function dns(){
 const {box,head,main}=panel('AdGuard Home','dns');
 const go=el('a','em-open',T('打开面板 ↗','Open ↗'));go.target='_blank';go.rel='noopener noreferrer';head.append(go);
 const update=repeat(box,30000,async()=>{
  const d=await read('dns');
  go.hidden=!d.port;
  if(d.port)go.href='http://'+location.hostname+':'+Number(d.port)+'/';
  if(d.status==='login'){
   go.textContent=T('登录 ↗','Sign in ↗');
   const btn=el('button','em-retry',T('重新读取','Retry'));btn.type='button';btn.onclick=update;
   main.replaceChildren(el('b','',T('登录后查看拦截统计','Sign in to view filtering stats')),
    el('p','',T('用当前浏览器登录 AdGuard Home，返回后自动更新。','Sign in to AdGuard Home in this browser and return.')),btn);
   return;
  }
  if(d.status!=='ok')throw Error();
  go.textContent=T('打开面板 ↗','Open ↗');
  const bins=Array.isArray(d.bins)?d.bins:[];
  const chart=el('div','em-bars'),max=Math.max(1,...bins);
  for(const v of bins){
   const bar=el('i');bar.style.height=Math.max(2,100*v/max)+'%';bar.title=number(v);chart.append(bar)
  }
  const pct=d.total?(100*d.blocked/d.total).toFixed(1)+'%':'—';
  const units={hours:T('小时','h'),days:T('天','d'),minutes:T('分钟','min')};
  main.replaceChildren(spread(T('已拦截 ','Blocked ')+number(d.blocked),pct,'em-rates'),chart,
   spread(T('DNS 查询 ','Queries ')+number(d.total),bins.length&&units[d.units]?T('最近 ','Last ')+bins.length+' '+units[d.units]:''));
 });
 return {box,update};
}
function history(){
 const {box,head,main}=panel(T('节点评分历史','Score history'),'score');
 const select=el('select');select.setAttribute('aria-label',T('选择节点','Select node'));head.append(select);
 let pick='',pinned=false;
 const update=repeat(box,15000,async()=>{
  const requested=pick,d=await read('history',pick);
  if(requested!==pick)return;
  if(!Array.isArray(d.nodes)||!d.nodes.length){main.textContent=T('等待 Guardian 检测','Waiting for Guardian');return}
  const opts=[new Option(T('跟随主线路','Follow active node'),'')];
  for(const node of d.nodes)opts.push(new Option([node.source,node.name].filter(Boolean).join(' / '),node.id));
  if(!d.nodes.some(n=>n.id===pick))pick='';
  if(!select.matches(':focus')||!select.options.length){select.replaceChildren(...opts);select.value=pick}
  const node=d.nodes.find(n=>n.id===d.id),points=Array.isArray(d.points)?d.points:[];
  const caption=el('div','em-caption',node?.name||'—');
  if(!points.length){main.replaceChildren(caption,el('p','',T('尚无评分记录，等待下次检测。','No ratings yet.')));return}
  const latest=points.at(-1),values=points.map(v=>v.score),line=plot([values],100,Math.max(2,values.length));
  const label=spread('','','em-scale'),cursor=el('div','em-cursor'),wrap=el('div','em-scrub');
  wrap.tabIndex=0;wrap.setAttribute('role','slider');wrap.setAttribute('aria-label',T('逐次查看评分','Review scores'));
  wrap.setAttribute('aria-valuemin','1');wrap.setAttribute('aria-valuemax',points.length);
  let index=points.length-1;
  function show(i){
   index=Math.max(0,Math.min(points.length-1,i));const pt=points[index];
   cursor.style.left=(points.length===1?100:100*index/(points.length-1))+'%';
   label.firstChild.textContent=time(pt.at)+' · '+(pt.main?T('主线路','Active'):T('备选','Standby'))+' · '+pt.score+T(' 分',' pts');
   label.lastChild.textContent=(index+1)+' / '+points.length;
   wrap.setAttribute('aria-valuenow',index+1);wrap.setAttribute('aria-valuetext',label.firstChild.textContent);
  }
  wrap.append(line,cursor);show(index);
  const scrub=e=>{const r=wrap.getBoundingClientRect();show(Math.round((e.clientX-r.left)/r.width*(points.length-1)))};
  wrap.onpointermove=scrub;wrap.onpointerdown=scrub;wrap.onpointerleave=()=>show(points.length-1);
  wrap.onkeydown=e=>{if(['ArrowLeft','ArrowRight'].includes(e.key)){e.preventDefault();show(index+(e.key==='ArrowLeft'?-1:1))}};
  if(!main.matches(':focus-within')||!pinned){
   const top=spread('',latest.score+' / 100','em-rates');top.firstChild.replaceWith(caption);
   main.replaceChildren(top,wrap,label);pinned=true;
  }
 });
 select.onchange=()=>{pick=select.value;pinned=false;main.textContent='…';update()};
 return {box,update};
}
function mount(){
 const target=document.querySelector('.et-dashboard')||document.querySelector('#pwg')||document.querySelector('#view')||document.querySelector('#maincontent .container');
 if(!target||!window.L||!document.body.classList.contains('logged-in')&&!document.body.classList.contains('et'))return false;
 if(home&&!document.documentElement.dataset.argonMode&&!target.matches('.et-dashboard'))return false;
 if(home&&document.body.classList.contains('et')&&!target.matches('.et-dashboard'))return false;
 const area=el('div','em-area');
 const panels=(home?[traffic,dns,history]:guard?[history]:ad?[dns]:[traffic]).map(fn=>fn());
 panels.forEach(p=>area.append(p.box));
 if(target.matches('.et-dashboard'))target.querySelector('.et-cards').after(area);
 else if(target.matches('#pwg'))target.before(area);
 else (document.querySelector('#tabmenu')||target).before(area);
 panels.forEach(p=>p.update());return true;
}
const wait=setInterval(()=>{if(mount())clearInterval(wait)},250);
setTimeout(()=>clearInterval(wait),20000);
})();
