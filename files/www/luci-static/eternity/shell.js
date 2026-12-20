(() => {
'use strict';
const $=(q,p=document)=>p.querySelector(q), all=(q,p=document)=>Array.from(p.querySelectorAll(q));
const el=(t,c,text)=>{const x=document.createElement(t); if(c)x.className=c;if(text!=null)x.textContent=text;return x};
const paths={
 light:'M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0M12 1v2m0 18v2M1 12h2m18 0h2M4 4l1.5 1.5m13 13L20 20M4 20l1.5-1.5m13-13L20 4',
 dark:'M21 14A9.5 9.5 0 0 1 10 3a9.4 9.4 0 1 0 11 11Z',
 system:'M4 4h16q2 0 2 2v9q0 2-2 2H4q-2 0-2-2V6q0-2 2-2M12 17v3m-4 0h8',
 home:'M3 4h7v7H3zM14 4h7v4h-7zM3 15h7v5H3zM14 12h7v8h-7z',
 graph:'M2 13h5l3-9 4 16 3-10 2 3h3',
 logs:'M5 3h14v18H5zM9 8h6m-6 4h6m-6 4h3',
 network:'M3 5h18v10H3zM7 19h10m-5-4v4M6 9h1m3 0h1',
 shield:'M12 2l8 3v6q0 7-8 11-8-4-8-11V5zM8 12l3 3 5-6',
 globe:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M2 12h20M12 2q-8 10 0 20 8-10 0-20',
 plane:'M2 10L22 3l-7 19-4-9zM11 13 22 3',
 lock:'M5 10h14v11H5zM8 10V7a4 4 0 0 1 8 0v3M12 14v3',
 dots:'M5 6h.1M12 6h.1M19 6h.1M5 12h.1M12 12h.1M19 12h.1M12 18h.1',
 bars:'M5 19v-6M12 19V5M19 19V9',
 settings:'M3 6h5m4 0h9M3 12h10m4 0h4M3 18h4m4 0h10M8 4v4m9 2v4M7 16v4',
 out:'M10 4H4v16h6m5-13 5 5-5 5M8 12h12',
 clock:'M22 12a10 10 0 1 1-20 0 10 10 0 1 1 20 0M12 6v6l4 2',
 chevron:'M9 5l7 7-7 7',menu:'M3 5h18v14H3zM9 5v14',
 refresh:'M20 10a8 8 0 1 0-1 6M20 4v6h-6',
 search:'M18 10a7.5 7.5 0 1 1-15 0 7.5 7.5 0 1 1 15 0M16 16l5 5',
 chip:'M5 5h14v14H5zM9 9h6v6H9zM9 2v3m6-3v3M9 19v3m6-3v3M2 9h3m-3 6h3m14-6h3m-3 6h3',
 disk:'M6 4h12l4 10v6H2v-6zM2 14h20m-5 3h1m-5 0h.2',
 warn:'M12 3 2 21h20zM12 10v4m0 3v.2',more:'M5 12h.1m6.9 0h.1m6.9 0h.1',
};
function icon(name){
 const svg=document.createElementNS('http://www.w3.org/2000/svg','svg');
 svg.setAttribute('viewBox','0 0 24 24');svg.setAttribute('aria-hidden','true');
 const p=document.createElementNS(svg.namespaceURI,'path');
 p.setAttribute('d',paths[name]||paths.more);
 p.setAttribute('stroke-width',name==='dots'||name==='more'?4:name==='bars'?3:1.85);
 svg.append(p);return svg
}
const styleMap={
 overview:['home','#087aff','系统概览'],realtime:['graph','#00a9a4','实时信息'],logs:['logs','#8491a4','系统日志'],
 passwall:['plane','#009ae9','PassWall'],passwall_guardian:['shield','#5b56dd','Guardian'],
 adguardhome:['shield','#24af64','AdGuard Home'],tailscale:['dots','#343740','Tailscale'],nlbw:['bars','#ff912d','带宽监控'],
 network:['network','#007aff','网络接口'],diagnostics:['graph','#10aaa1','网络诊断'],
 firewall:['lock','#ff6248','防火墙'],system:['settings','#788494','系统设置'],admin:['lock','#85899a','管理权'],
 'package-manager':['home','#ab65dd','软件包'],logout:['out','#8e8e93','退出登录']
};
const zh=document.body.className.includes('lang_zh'), T=(a,b)=>zh?a:b;
const themeKey='eternity.appearance', systemDark=matchMedia('(prefers-color-scheme: dark)');
const modes={light:T('浅色','Light'),dark:T('深色','Dark'),system:T('跟随系统','System')};
const picker=el('div','et-appearance');
picker.setAttribute('role','group');
picker.setAttribute('aria-label',T('主题外观','Appearance'));
let choice='system';
function applyTheme(value){
 choice=Object.hasOwn(modes,value)?value:'system';
 document.documentElement.dataset.etTheme=choice==='system'?(systemDark.matches?'dark':'light'):choice;
 for(const b of picker.children)b.setAttribute('aria-pressed',String(b.dataset.choice===choice));
}
for(const [key,label] of Object.entries(modes)){
 const button=el('button');
 button.type='button';button.dataset.choice=key;button.title=label;
 button.setAttribute('aria-label',label);button.append(icon(key));
 button.onclick=()=>{applyTheme(key);try{localStorage.setItem(themeKey,key)}catch{}};
 picker.append(button);
}
try{applyTheme(localStorage.getItem(themeKey))}catch{applyTheme('system')}
systemDark.addEventListener('change',()=>applyTheme(choice));
window.addEventListener('storage',e=>{if(e.key===themeKey||e.key===null)applyTheme(e.newValue)});
const body=document.body,main=$('#maincontent');
if(!main)return;
document.title='OpenWrt by Eternity · '+document.title.split(' | ').pop();
const page=body.dataset.page||(/^\/cgi-bin\/luci\/(admin\/?)?$/.test(location.pathname)?'admin-status-overview':'');
function activate(){
 const menu=$('#topmenu');
 if(!menu||!$('.dropdown-menu a',menu))return false;
 const links=all('a[href]',menu).filter(a=>!a.classList.contains('menu')&&a.getAttribute('href')!=='#');
 const items=links.map(a=>{
  const path=a.pathname.split('/admin/')[1]||'';
  const [group,key]=path.split('/');
  const code=key||group;
  const [glyph,color,label]=styleMap[code]||['more','#85899a'];
  return {a,path,group,code,glyph,color,label:zh&&label?label:a.textContent.trim(),
   active:page==='admin-'+path.replaceAll('/','-')||page.startsWith('admin-'+path.replaceAll('/','-')+'-')};
 }).filter(i=>i.path);
 if(!items.length)return false;
 const current=items.find(i=>i.active);
 const side=el('aside','et-side'),brand=el('a','et-brand');
 brand.href=items.find(i=>i.code==='overview')?.a.href||'/';
 const wordmark=el('span','','OpenWrt');wordmark.append(el('small','','by Eternity'));
 brand.append(el('i'),wordmark);
 const search=el('label','et-search'),input=el('input');
 input.type='search';input.placeholder=T('搜索设置','Search');input.setAttribute('aria-label',input.placeholder);
 search.append(icon('search'),input);
 const nav=el('nav','et-nav');nav.setAttribute('aria-label',T('主导航','Navigation'));
 side.append(brand,search,nav);
 function link(item,full=false){
  const a=el('a','et-link'),im=el('i','et-app');
  im.style.setProperty('--tint',item.color);im.append(icon(item.glyph));
  a.href=item.a.href;a.append(im,el('span','',item.label));
  if(item.active)a.setAttribute('aria-current','page');
  if(full)a.append(icon('chevron'));
  return a
 }
 const pick=keys=>keys.map(k=>items.find(i=>i.code===k)).filter(Boolean);
 const services=items.filter(i=>i.group==='services');
 const sections=[[T('状态','Status'),pick(['overview','realtime','logs'])],
 [T('服务','Services'),services],[T('管理','Manage'),pick(['network','firewall','system','package-manager'])]];
 const assigned=sections.flatMap(s=>s[1]);
 const rest=items.filter(i=>!assigned.includes(i)&&i.code!=='logout');
 const extra=el('details','et-extra'),summary=el('summary','et-link',T('更多设置','More settings'));
 summary.prepend(icon('more'));summary.append(icon('chevron'));extra.append(summary);
 extra.open=rest.includes(current);
 function show(){
  const term=input.value.trim().toLowerCase();nav.replaceChildren();
  for(const [title,arr] of term?[[T('搜索结果','Results'),items.filter(i=>i.code!=='logout'&&(i.label+' '+i.a.textContent+' '+i.path).toLowerCase().includes(term))]]:sections){
   if(!arr.length)continue;
   nav.append(el('h3','',title));for(const i of arr)nav.append(link(i))
  }
  if(!nav.childElementCount&&term)nav.append(el('p','',T('未找到设置','No matches')));
  if(!term&&rest.length)nav.append(extra)
 }
 rest.forEach(i=>extra.append(link(i)));show();input.oninput=show;
 const logout=items.find(i=>i.code==='logout');if(logout)side.append(link(logout));
 const shade=el('button','et-shade'),top=el('div','et-top'),toggle=el('button','et-toggle'),refresh=el('button','et-refresh');
 for(const b of [toggle,shade,refresh])b.type='button';
 toggle.append(icon('menu'));toggle.setAttribute('aria-label',T('切换侧栏','Toggle sidebar'));shade.setAttribute('aria-label',T('关闭导航','Close navigation'));
 refresh.title=T('重新载入页面','Reload page');refresh.setAttribute('aria-label',refresh.title);refresh.append(icon('refresh'));refresh.onclick=()=>location.reload();
 const open=on=>{body.classList.toggle('et-open',on);toggle.setAttribute('aria-expanded',String(on));if(on)input.focus();else toggle.focus()};
 toggle.onclick=()=>open(!body.classList.contains('et-open'));shade.onclick=()=>open(false);
 document.addEventListener('keydown',e=>{if(e.key==='Escape'&&body.classList.contains('et-open'))open(false)});
 top.append(toggle,el('h1','',current?.label||$('header .brand')?.textContent));
 const indicators=$('#indicators');if(indicators){top.append(indicators);const poll=$('[data-indicator=poll-status]',indicators);if(poll&&zh)poll.textContent='自动刷新'}
 top.append(picker);
 if(current?.code==='overview')top.append(refresh);
 main.prepend(top);body.prepend(side,shade);body.classList.add('et');
 const warning=$(':scope > .warning:has(a[href*="/system/admin"])',main);
 if(warning){
  warning.classList.add('et-warning');warning.prepend(icon('warn'));
  if(zh&&$('p',warning))$('p',warning).textContent='尚未设置管理员密码';
  $('a',warning).textContent=T('设置密码','Set password');
 }
 if(current?.code==='overview')overview(services,link)
 return true
}
// Read the last Guardian snapshot only. Never launch probes from the browser.
function healthCard(item){
 const tile=el('a','et-health et-panel');
 tile.href=item.a.href;
 const title=el('div','et-health-header'),badge=el('span','et-health-state');
 title.append(icon('shield'),el('h2','','Guardian'),badge,icon('chevron'));
 const node=el('strong','et-health-node'),detail=el('div','et-health-meta');
 const metrics=el('div','et-health-metrics'),bars=el('div','et-health-bars');
 const first=el('span'),last=el('span');
 metrics.append(first,last);
 const trend=el('div','et-health-trend');trend.append(metrics,bars);
 const line=el('div','et-health-line');line.append(node,detail);
 const row=el('div','et-health-row');row.append(line,trend);tile.append(title,row);
 function clear(label,reason){
  tile.dataset.state='idle';badge.textContent=label;node.textContent=reason;
  detail.textContent='';trend.hidden=true;
 }
 clear(T('读取中','Loading'),T('正在读取线路状态…','Reading route status…'));
 function update(d){
  const p=d.policy,s=d.status,v=d.nodes.find(x=>x.id===d.active);
  if(!p.enabled)return clear(T('未启用','Off'),T('监控已关闭','Monitoring is off'));
  if(d.issue||s.error||d.pending)return clear(T('需检查','Check'),d.pending?T('正在验证切换','Verifying transition'):T('请检查 Guardian 状态','Check Guardian status'));
  if(!v||s.node!==d.active||!s.at||!s.last?.length)return clear(T('待检测','Pending'),v?.name||T('等待首次检测','Waiting for first check'));
  const age=d.now-s.at;
  if(age<0||age>Math.max(120,3*p.interval))return clear(T('数据过期','Stale'),v.name);
  const healthy=s.last.every(x=>x.state==='ok');
  const marks=(s.trend||'').slice(-60);
  const recovered=healthy&&marks.endsWith('-');
  badge.textContent=!healthy?T('需检查','Check'):recovered?T('复查通过','Recovered'):T('检测通过','Passed');
  tile.dataset.state=healthy?'ok':'warn';
  node.textContent=[v.provider,v.name].filter(Boolean).join(' / ');
  const pieces=[p.auto?T('自动切换','Auto failover'):T('仅监控','Monitor only')];
  if(d.nodes.some(x=>x.selectedName))pieces.push(T('订阅 ','Feed ')+d.nodes.filter(x=>x.selectedName).length+' / '+d.nodes.length);
  else pieces.push(d.nodes.length+T(' 个节点',' nodes'));
  pieces.push(T('本地 ','Local ')+new Date(s.at*1000).toLocaleTimeString(zh?'zh-CN':'en-GB',{hour12:false}));
  detail.textContent=pieces.join(' · ');
  trend.hidden=!marks;
  const passed=Array.from(marks).filter(c=>c==='+').length;
  first.textContent=T('最近首测通过','First checks passed');
  last.textContent=passed+' / '+marks.length;
  bars.replaceChildren(...Array.from(marks.padStart(60),c=>el('i',c==='+'?'ok':c==='-'?'miss':'')));
  bars.title=T('每格一次首测，橙色表示首测失败，右侧最新','One initial check per bar. Orange indicates failure. Latest on right.');
 }
 let busy=false;
 async function poll(){
  if(busy||document.hidden||!tile.isConnected)return;
  if($('#indicators [data-indicator="poll-status"][data-style="inactive"]')){
   clear(T('刷新已暂停','Paused'),T('恢复页面刷新后更新','Resume page refresh to update'));return;
  }
  busy=true;
  const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),8000);
  try{
   const url=new URL(item.a.href);url.pathname=url.pathname.replace(/\/$/,'')+'/status';
   const res=await fetch(url,{mode:'same-origin',cache:'no-store',signal:controller.signal});
   if(!res.ok)throw Error();
   update(await res.json());
  }catch{clear(T('读取失败','Unavailable'),T('暂时无法读取检测结果','Unable to read checks'))}
  finally{clearTimeout(timer);busy=false}
 }
 document.addEventListener('visibilitychange',poll);
 setInterval(poll,15000);
 return {tile,poll};
}
function overview(services,link){
 const view=$('#view');if(!view)return;
 const dash=el('section','et-dashboard');
 const hero=el('div','et-hero'),status=el('div','et-status',T('系统运行中','System running'));
 const name=el('h2'),model=el('div','et-model'),version=el('div','et-version');
 hero.append(status,name,model,version);
 const cards=el('div','et-cards'),split=el('div','et-split');
 const stats=['clock','chip','disk'].map((ic,i)=>{
  const card=el('div','et-card'),caption=el('div','et-caption',[T('运行时间','Uptime'),T('内存使用','Memory'),T('磁盘空间','Storage')][i]);
  caption.prepend(icon(ic));const value=el('strong'),sub=el('small'),bar=el('div','et-bar');
  card.append(caption,value,sub);if(i)card.append(bar);cards.append(card);return {value,sub,bar}
 });
 const info=el('div','et-panel'),apps=el('div','et-panel');
 info.append(el('h2','',T('设备信息','Device information')));
 apps.append(el('h2','',T('服务','Services')));
 services.forEach(i=>apps.append(link(i,true)));
 const fields=[0,2,3,5,6,8].map((n,i)=>{
   const row=el('div','et-row'),v=el('span');
   row.append(el('span','',zh?['主机名','处理器','目标平台','内核版本','路由器时间','平均负载'][i]:['Hostname','Processor','Target','Kernel','Router time','Load'][i]),v);
   info.append(row);return {n,v}
 });
 split.append(info);if(services.length)split.append(apps);
 const button=el('button','et-details',T('完整系统状态','Full status'));button.type='button';button.append(icon('chevron'));
 button.setAttribute('aria-controls','view');button.setAttribute('aria-expanded','false');
 button.onclick=()=>{button.setAttribute('aria-expanded',String(view.classList.toggle('et-expanded')))};
 const guardian=services.find(i=>i.code==='passwall_guardian');
 const health=guardian&&healthCard(guardian);
 dash.append(hero,cards);
 if(health)dash.append(health.tile);
 dash.append(split,button);
 function sync(){
  const sections=all(':scope > .cbi-section',view);
  if(sections.length<3)return;
  const rows=all('tr',sections[0]).map(r=>r.cells[1]?.textContent.trim());
  if(rows.length<9||!rows[0])return;
  const mem=all('.cbi-progressbar',sections[1])[1],disk=$('.cbi-progressbar',sections[2]);
  if(!mem||!disk)return;
  name.textContent='OpenWrt by Eternity';model.textContent=rows[1].replace(/ · by Eternity$/i,'');
  const firmware=(rows[4]||'').split(' / ')[0].replace(/^OpenWrt by Eternity · /,'');
  const parts=firmware.split(/ (?=r[0-9]+-)/);
  version.replaceChildren(parts[0]);
  if(parts[1])version.append(el('span','et-build',' '+parts[1]));
  fields.forEach(({n,v})=>v.textContent=rows[n]||'—');
  stats[0].value.textContent=rows[7];stats[0].sub.textContent=T('自上次启动以来','Since last boot');
  [mem,disk].forEach((node,i)=>{
    const {value,sub,bar}=stats[i+1],text=node.title||'',pct=Number(text.match(/([\d.]+)%/)?.[1]);
    value.textContent=Number.isFinite(pct)?pct+'%':'—';sub.textContent=text.split(' (')[0];
    bar.style.setProperty('--pct',(Math.max(0,Math.min(100,pct||0)))+'%');
  });
  if(!dash.isConnected){view.before(dash);body.classList.add('et-overview');health?.poll()}
 }
 new MutationObserver(sync).observe(view,{childList:true,subtree:true,characterData:true});sync()
}
if(!activate()){
 const watch=new MutationObserver(()=>{if(activate())watch.disconnect()});
 watch.observe(document.body,{subtree:true,childList:true});
 setTimeout(()=>watch.disconnect(),60000);
}
})();
