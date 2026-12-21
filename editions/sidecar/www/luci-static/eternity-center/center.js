(function () {
  'use strict';

  var root = document.getElementById('ec');
  if (!root) return;
  var BASE = root.getAttribute('data-base') || '';
  var TOKEN = root.getAttribute('data-token') || '';

  var TABS = [
    { id: 'quality', label: '网络质量' },
    { id: 'guardian', label: 'Guardian Pro' },
    { id: 'traffic', label: '流量分析' },
    { id: 'exit', label: '出口身份' }
  ];
  var TARGETS = [
    { k: 'gw', label: '网关' }, { k: 'dns', label: 'DNS' }, { k: 'cn', label: '国内' },
    { k: 'intl', label: '国际' }, { k: 'chatgpt', label: 'ChatGPT' }, { k: 'claude', label: 'Claude' },
    { k: 'gemini', label: 'Gemini' }, { k: 'github', label: 'GitHub' }
  ];
  var state = {
    tab: 'quality', data: null, target: 'gw', probePending: false,
    wertc: { running: false, results: [] }, loading: false
  };


  function esc(s) {
    return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
      return ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c];
    });
  }
  function fmtMs(v) {
    if (v == null) return '—';
    return (Math.round(v * 10) / 10) + ' ms';
  }
  function fmtBytes(n) {
    n = Number(n) || 0;
    var u = ['B', 'KB', 'MB', 'GB', 'TB'], i = 0;
    while (n >= 1024 && i < u.length - 1) { n /= 1024; i++; }
    return (i === 0 ? Math.round(n) : n.toFixed(n >= 100 ? 0 : n >= 10 ? 1 : 2)) + ' ' + u[i];
  }
  function timeAgo(sec) {
    var d = Math.max(0, Math.round(Date.now() / 1000 - Number(sec)));
    if (d < 60) return d + ' 秒前';
    if (d < 3600) return Math.floor(d / 60) + ' 分钟前';
    if (d < 86400) return Math.floor(d / 3600) + ' 小时前';
    return Math.floor(d / 86400) + ' 天前';
  }
  function fmtAt(sec) {
    var d = new Date(Number(sec) * 1000);
    if (isNaN(d.getTime())) return '—';
    function p(x) { return x < 10 ? '0' + x : '' + x; }
    return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) + ' ' + p(d.getHours()) + ':' + p(d.getMinutes());
  }
  function clamp(v, a, b) { return v < a ? a : v > b ? b : v; }

  function fetchData() {
    if (state.loading) return Promise.resolve();
    state.loading = true;
    return fetch(BASE + '/data', { credentials: 'same-origin' })
      .then(function (r) { return r.json(); })
      .then(function (d) { state.loading=false;state.data = normalize(d); render(); })
      .catch(function (e) { if (!state.data) root.innerHTML = '<div class="ec-header"><h1>网络中心</h1></div><div class="ec-card ec-bad">加载失败：' + esc(e.message) + '</div>'; })
      .then(function () { state.loading = false; });
  }
  function normalize(d) {
    d = d && typeof d === 'object' ? d : {};
    d.history = Array.isArray(d.history) ? d.history : [];
    d.guardian = d.guardian && typeof d.guardian === 'object' ? d.guardian : {};
    d.guardian.nodes = Array.isArray(d.guardian.nodes) ? d.guardian.nodes : [];
    d.guardian.providers = Array.isArray(d.guardian.providers) ? d.guardian.providers : [];
    d.traffic = d.traffic && typeof d.traffic === 'object' ? d.traffic : {};
    d.traffic.devices = Array.isArray(d.traffic.devices) ? d.traffic.devices : [];
    d.traffic.connections = Array.isArray(d.traffic.connections) ? d.traffic.connections : [];
    d.proxy = d.proxy && typeof d.proxy === 'object' ? d.proxy : {};
    d.proxy.devices = d.proxy.devices && typeof d.proxy.devices === 'object' ? d.proxy.devices : {};
    d.domains = Array.isArray(d.domains) ? d.domains : [];
    d.exits = Array.isArray(d.exits) ? d.exits : [];
    return d;
  }

  function latest() {
    var h = state.data && state.data.history || [];
    return h.length ? h[h.length - 1] : null;
  }
  function checkLabel(c) {
    if (!c) return '<span class="ec-mute">—</span>';
    return c.ok ? '<span class="ec-ok">正常</span>' : '<span class="ec-bad">异常 '+esc(c.code||'')+'</span>';
  }
  function renderHeader() {
    return '<div class="ec-header">' +
      '<h1>网络中心</h1>' +
      '<button class="ec-btn" id="ec-refresh"' + (state.loading ? ' disabled' : '') + '>' + (state.loading ? '刷新中…' : '刷新') + '</button>' +
      '</div>' +
      '<div class="ec-tabs">' +
      TABS.map(function (t) {
        return '<button class="ec-btn' + (state.tab === t.id ? ' ec-active' : '') + '" data-tab="' + t.id + '">' + esc(t.label) + '</button>';
      }).join('') +
      '</div>';
  }

  function renderQuality() {
    var d = state.data, h = d.history, last = latest();
    var checks = last && last.checks || {};
    var cards = '<div class="ec-grid ec-overview">' + TARGETS.map(function(t) {
      var c=checks[t.k];
      return '<button class="ec-card ec-point'+(state.target===t.k?' ec-selected':'')+'" data-target="'+t.k+'"><span class="ec-row"><strong>'+t.label+'</strong>'+checkLabel(c)+'</span><span class="ec-big">'+fmtMs(c && c.ms)+'</span><span class="ec-mute">'+rate(t.k)+(c && c.loss!=null?' · 丢包 '+Number(c.loss)+'%':'')+'</span></button>';
    }).join('')+'</div>';
    var advice = last && last.advice ? '<div class="ec-card"><strong>诊断建议</strong><div class="ec-mute">' + esc(last.advice) + '</div></div>' : '';

    return '<div class="ec-card ec-row"><strong>最近 24 小时 · 每 5 分钟采样</strong><span class="ec-mute">'+(last?esc(fmtAt(last.at)):'等待首轮采样')+'</span></div>'+cards+
      '<div class="ec-card"><h3>'+TARGETS.find(t=>t.k===state.target).label+' · 耗时趋势</h3>'+chartSvg(h,state.target)+
      '<p class="ec-mute">点击上方卡片切换。网关取 4 次 Ping 均值，DNS 查询 chatgpt.com。国内和国际使用默认路由访问百度和 example.com。四个应用通过 PassWall 请求 robots.txt，耗时包含建立连接和等待响应，HTTP 2xx 或 3xx 记为通过。</p></div>'+advice;
  }
  function rate(k) {
    var all=state.data.history.map(h=>(h.checks||{})[k]).filter(Boolean);
    var ok=all.filter(c=>c.ok).length;
    return all.length?(100*ok/all.length).toFixed(1)+'% · '+ok+'/'+all.length:'等待采样';
  }
  function scores() {
    const id=state.data.guardian.active;
    const rows=state.data.history.filter(h=>id&&h.node===id);
    let since=0;
    for (const h of state.data.history) {
      if(!id || h.node!==id || !h.checks?.chatgpt?.ok) since=0;
      else if(!since) since=h.at;
    }
    return '<p class="ec-mute">当前节点的 ChatGPT 连续通过记录始于 '+(since?esc(fmtAt(since)):'暂无记录')+'，只统计采样时刻。</p><div class="ec-grid">'+TARGETS.slice(4).map(t=>{
      const samples=rows.filter(h=>h.checks?.[t.k]), good=samples.filter(h=>h.checks[t.k].ok).length;
      return '<div class="ec-card"><strong>'+t.label+'</strong><div>'+(samples.length?Math.round(100*good/samples.length)+' 分 · '+good+'/'+samples.length:'等待采样')+'</div></div>';
    }).join('')+'</div>';
  }

  function chartSvg(history, key) {
    var pts = [];
    var now = history.length ? history[history.length-1].at : Date.now() / 1000, from = now - 86400;
    history.forEach(function (h) {
      var c = h.checks && h.checks[key];
      if (c && c.ok && c.ms != null && Number(h.at) >= from) pts.push([Number(h.at), Number(c.ms)]);
    });
    var W = 640, H = 220, PL = 44, PR = 12, PT = 12, PB = 24;
    if (!pts.length) return '<div class="ec-mute">该目标最近 24 小时无延迟数据</div>';
    var max = 0;
    pts.forEach(function (p) { if (p[1] > max) max = p[1]; });
    max = Math.max(10, max * 1.1);
    function x(t) { return PL + (t - from) / 86400 * (W - PL - PR); }
    function y(v) { return PT + (1 - v / max) * (H - PT - PB); }
    var path = pts.map(function (p, i) { return (i ? 'L' : 'M') + x(p[0]).toFixed(1) + ' ' + y(p[1]).toFixed(1); }).join(' ');
    var grid = [0, 0.25, 0.5, 0.75, 1].map(function (f) {
      var yy = y(max * f);
      return '<line x1="' + PL + '" y1="' + yy.toFixed(1) + '" x2="' + (W - PR) + '" y2="' + yy.toFixed(1) + '" stroke="var(--ec-line)" stroke-dasharray="3 4"/>' +
        '<text x="' + (PL - 6) + '" y="' + (yy + 4).toFixed(1) + '" text-anchor="end" font-size="10" fill="var(--ec-mute)">' + Math.round(max * f) + '</text>';
    }).join('');
    var labels = [-24, -18, -12, -6, 0].map(function (hh) {
      var t = now + hh * 3600, xx = x(t);
      return '<text x="' + xx.toFixed(1) + '" y="' + (H - 6) + '" text-anchor="middle" font-size="10" fill="var(--ec-mute)">' + (hh === 0 ? '现在' : hh + 'h') + '</text>';
    }).join('');
    var lastPt = pts[pts.length - 1];
    var dots = pts.map(function (p) {
      return '<circle cx="' + x(p[0]).toFixed(1) + '" cy="' + y(p[1]).toFixed(1) + '" r="2.5" fill="var(--ec-accent)"><title>' + esc(fmtAt(p[0]) + ' · ' + fmtMs(p[1])) + '</title></circle>';
    }).join('');
    return '<div class="ec-chartwrap"><svg viewBox="0 0 ' + W + ' ' + H + '" preserveAspectRatio="xMidYMid meet" class="ec-chart">' +
      grid + labels +
      '<path d="' + path + '" fill="none" stroke="var(--ec-accent)" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>' +
      dots +
      '<circle cx="' + x(lastPt[0]).toFixed(1) + '" cy="' + y(lastPt[1]).toFixed(1) + '" r="4" fill="var(--ec-accent)"/>' +
      '</svg></div>';
  }

  function renderGuardian() {
    var g = state.data.guardian, nodes = g.nodes;
    var active = g.active, worst = 100;
    nodes.forEach(function (n) { if (n.unstable || n.id === active) worst = Math.min(worst, Number(n.score) || 0); });
    var activeNode = nodes.filter(function (n) { return n.id === active; })[0];
    var cards = nodes.slice().sort((a,b)=>Number(b.id===active)-Number(a.id===active)).slice(0,8).map(function (n) {
      var cls = n.id === active ? ' ec-active' : '';
      var hist = Array.isArray(n.history) ? n.history : [];
      var best = n.id === (g.best && g.best.name) || n.name === (g.best && g.best.name);
      return '<div class="ec-card ec-node' + cls + '">' +
        '<div class="ec-row"><strong>' + esc(n.name) + '</strong>' +
        (n.id === active ? '<span class="ec-ok">当前</span>' : '') +
        (best ? '<span class="ec-ok">最优</span>' : '') +
        (n.unstable ? '<span class="ec-bad">不稳定</span>' : '') + '</div>' +
        '<div class="ec-mute">' + esc(n.provider || '') + ' · 连续通过次数 ' + esc(n.streak || 0) + '</div>' +
        '<div class="ec-big">' + esc(n.score != null ? n.score : '—') + '</div>' +
        '<div class="ec-mute">评分 · 样本 ' + esc(n.good || 0) + '/' + esc(n.n || 0) + '</div>' +
        '<div class="ec-mini">' + nodeHistorySvg(hist) + '</div>' +
        '</div>';
    }).join('') || '<div class="ec-mute">暂无节点</div>';

    var providers = g.providers.slice().sort(function (a, b) { return (b.rate || 0) - (a.rate || 0); }).map(function (p) {
      return '<tr><td>' + esc(p.name) + '</td><td>' + (Math.round((p.rate || 0) * 1000) / 10) + '%</td><td>' + esc(p.good || 0) + '/' + esc(p.n || 0) + '</td></tr>';
    }).join('');
    var ranking = nodes.slice().sort(function (a, b) { return (b.score || 0) - (a.score || 0); }).map(function (n, i) {
      return '<tr><td>' + (i + 1) + '</td><td>' + esc(n.name) + '</td><td class="ec-ok">' + esc(n.score != null ? n.score : '—') + '</td><td>' + esc(n.good || 0) + '/' + esc(n.n || 0) + '</td></tr>';
    }).join('');

    var iso = state.data.isolation ? 'checked' : '';
    return '<div class="ec-card"><h3>当前节点 · 24 小时连通评分</h3>'+scores()+'<p class="ec-mute">评分按本节点站点探测通过率计算。隔离不影响手动切换和复测，复测通过后恢复。若一组候选全部被隔离，会按原策略重试。</p></div><div class="ec-card">' +
      '<div class="ec-row"><strong>自动隔离</strong><label class="ec-row"><input type="checkbox" id="ec-isolate"' + iso + '> 连续 3 次失败后，自动切换时跳过该备用节点</label></div>' +
      '<div class="ec-mute">当前：' + (activeNode ? esc(activeNode.name) : '<span class="ec-bad">无可用节点</span>') +
      (g.best ? ' · 今日最佳（最近 30 条中的今日记录，至少 3 次） ' + esc(g.best.name) + '（平均 ' + esc(g.best.avg) + '）' : '') + '</div>' +
      '</div>' +
      '<div class="ec-grid">' + cards + '</div>' +
      '<div class="ec-grid">' +
      '<div class="ec-card"><h3>节点排名</h3><table class="ec-table"><thead><tr><th>#</th><th>节点</th><th>评分</th><th>正常/样本</th></tr></thead><tbody>' + (ranking || '<tr><td colspan="4" class="ec-mute">无数据</td></tr>') + '</tbody></table></div>' +
      '<div class="ec-card"><h3>订阅通过率</h3><table class="ec-table"><thead><tr><th>来源</th><th>成功率</th><th>正常/样本</th></tr></thead><tbody>' + (providers || '<tr><td colspan="3" class="ec-mute">无数据</td></tr>') + '</tbody></table></div>' +
      '</div>';
  }

  function nodeHistorySvg(hist) {
    if (!hist || !hist.length) return '<div class="ec-mute">无历史</div>';
    var W = 240, H = 60, P = 4;
    var minS = 0, maxS = 100;
    hist.forEach(function (h) { var s = Number(h[1]); if (!isNaN(s)) { minS = Math.min(minS, s); maxS = Math.max(maxS, s); } });
    if (maxS - minS < 10) { minS = Math.max(0, maxS - 10); }
    var t0 = Number(hist[0][0]), t1 = Number(hist[hist.length - 1][0]);
    function x(t) { return t1 === t0 ? W / 2 : P + (t - t0) / (t1 - t0) * (W - 2 * P); }
    function y(v) { return P + (1 - (v - minS) / Math.max(1,maxS - minS)) * (H - 2 * P); }
    var path = hist.map(function (h, i) { return (i ? 'L' : 'M') + x(Number(h[0])).toFixed(1) + ' ' + y(Number(h[1])).toFixed(1); }).join(' ');
    var lastH = hist[hist.length - 1];
    return '<svg viewBox="0 0 ' + W + ' ' + H + '" class="ec-chart" preserveAspectRatio="none">' +
      '<path d="' + path + '" fill="none" stroke="var(--ec-accent)" stroke-width="1.8" stroke-linejoin="round"/>' +
      '<circle cx="' + x(Number(lastH[0])).toFixed(1) + '" cy="' + y(Number(lastH[1])).toFixed(1) + '" r="2.8" fill="var(--ec-accent)"><title>' + esc('评分 ' + lastH[1] + (lastH[2] ? ' · ' + lastH[2] : '')) + '</title></circle>' +
      '</svg>';
  }

  function dailyPanel(d) {
    const areas=d?.areas||{}, total=Object.values(areas).reduce((sum,x)=>sum+Number(x),0);
    const lines=Object.entries({cn:'国内地址',outside:'其他公网地址',unknown:'未分类'}).map(([key,label])=>{
      const value=Number(areas[key]||0);
      return '<div class="ec-row">'+label+'<strong>'+fmtBytes(value)+' · '+(total?(100*value/total).toFixed(1)+'%':'—')+'</strong></div>';
    }).join('');
    const nodes=Object.values(d?.nodes||{}).sort((a,b)=>b.bytes-a.bytes).map(n=>'<div class="ec-row"><span>'+esc(n.name)+'</span><strong>'+fmtBytes(n.bytes)+'</strong></div>').join('');
    return '<div class="ec-grid"><div class="ec-card"><h3>今日代理 TCP · 目标分布</h3>'+lines+'<p class="ec-mute">按 PassWall 的 chnroute 匹配原始目的 IP，FakeIP 等计入未分类。</p></div><div class="ec-card"><h3>今日代理 TCP · 按节点估算</h3>'+nodes+'<p class="ec-mute">仅单一出站与 Guardian 一致且两次采样节点相同时归集。切换期间或多出站记为未归属，不等于订阅计费量。</p></div></div>';
  }
  function renderTraffic() {
    var t = state.data.traffic, p = state.data.proxy;
    var pdev = p.devices || {};
    var devs = t.devices || [];
    var devMap = {};
    devs.forEach(function (dv) { devMap[dv.ip] = dv; });
    var ips = {};
    devs.forEach(function (dv) { ips[dv.ip] = 1; });
    Object.keys(pdev).forEach(function (ip) { ips[ip] = 1; });
    var all = Object.keys(ips).map(function (ip) {
      var dv = devMap[ip] || { ip: ip, rx: 0, tx: 0, conns: 0 };
      var pd = pdev[ip] || { day: 0, month: 0, active: false };
      return { ip: ip, dv: dv, pd: pd };
    });

    var rows = all.map(function (x) {
      var total = (Number(x.dv.rx) || 0) + (Number(x.dv.tx) || 0);
      return '<tr><td>' + esc(x.ip) + '</td>' +
        '<td>' + fmtBytes(total) + ' <span class="ec-mute">↓' + fmtBytes(x.dv.rx) + ' ↑' + fmtBytes(x.dv.tx) + '</span></td>' +
        '<td>' + fmtBytes(x.pd.day) + '</td>' +
        '<td>' + fmtBytes(x.pd.month) + '</td>' +
        '<td>' + esc(x.dv.conns || 0) + '</td>' +
        '<td>' + (x.pd.active ? '<span class="ec-ok">有记录</span>' : '<span class="ec-mute">无记录</span>') + '</td></tr>';
    }).join('') || '<tr><td colspan="6" class="ec-mute">暂无设备</td></tr>';

    var conns = t.connections.length ? t.connections.map(function (c) {
      return '<tr><td>' + esc(c.ip) + '</td><td>' + esc(c.peer) + ':' + esc(c.port) + '</td><td>' + esc((c.proto || '').toUpperCase()) + '</td></tr>';
    }).join('') : '<tr><td colspan="3" class="ec-mute">暂无连接</td></tr>';

    var domains = state.data.domains.slice(0, 20).map(function (dm) {
      var max = state.data.domains[0] ? state.data.domains[0].count : 1;
      var w = Math.max(4, Math.round((dm.count || 0) / (max || 1) * 100));
      return '<div class="ec-row"><span class="ec-ell">' + esc(dm.name) + '</span><span class="ec-mute">' + esc(dm.count) + '</span></div>' +
        '<div class="ec-bar"><span style="width:' + w + '%"></span></div>';
    }).join('') || '<div class="ec-mute">暂无统计，请在同一浏览器登录 AdGuard Home 后刷新。</div>';

    return '<div class="ec-card">' +
      '<div class="ec-row"><strong>流量分类说明</strong></div>' +
      '<div class="ec-mute">周期总量来自 nlbwmon。代理估算约每 20 秒读取 IPv4 TCP 重定向连接的双向字节增量，短连接、UDP、计数器重置会造成遗漏。统计从采集开始，重启清零。代理采集状态 · '+esc(({ok:'正常',limited:'达到采样上限',partial:'部分数据',error:'不可用'})[p.status]||'未采样')+'</div>' +
      '</div>' +
      dailyPanel(p.daily)+'<div class="ec-card"><h3>每设备流量（nlbw 周期总量 / 代理估算）</h3>' +
      '<table class="ec-table"><thead><tr><th>设备</th><th>nlbw 全流量</th><th>代理估算·当日</th><th>代理估算·当月</th><th>连接数</th><th>代理状态</th></tr></thead><tbody>' + rows + '</tbody></table></div>' +
      '<div class="ec-grid">' +
      '<div class="ec-card"><h3>当前连接（最多显示 50 条，合计 ' + esc(t.count != null ? t.count : t.connections.length) + '）' + (t.ok === false ? ' <span class="ec-bad">连接信息不可用</span>' : '') + '</h3><table class="ec-table"><thead><tr><th>设备</th><th>目标</th><th>协议</th></tr></thead><tbody>' + conns + '</tbody></table></div>' +
      '<div class="ec-card"><h3>DNS 查询排行</h3>' + domains + '</div>' +
      '</div>';
  }

  function renderExit() {
    var exits = state.data.exits.slice().reverse();
    var latestExit = exits[0];
    var probeHtml = '<div class="ec-card">' +
      '<div class="ec-row"><strong>出口身份检测</strong><button class="ec-btn' + (state.probePending ? ' ec-active' : '') + '" id="ec-probe"' + (state.probePending ? ' disabled' : '') + '>' + (state.probePending ? '检测中…' : '检测出口') + '</button></div>' +
      '<div class="ec-mute">检测将访问 ident.me、ipwho.is 和 whoami.akamai.net 以识别出口 IP/ASN/地区；请确认后再执行，结果异步写入并在稍后刷新后显示。</div>' +
      (state.probePending ? '<div class="ec-mute">已提交，稍后点击刷新查看结果。</div>' : '') +
      '</div>';
    var latestHtml = '';
    if (latestExit) {
      var rows = (latestExit.rows || []).map(function (r) {
        return '<tr><td>' + esc(r.route === 'proxy' ? '代理' : '直连') + '</td><td>IPv' + esc(r.family) + '</td><td>' + (r.error ? '<span class="ec-bad">' + esc(r.error) + '</span>' : esc(r.ip || '—')) + '</td><td>' + esc(r.asn || '') + '</td><td>' + esc(r.isp || '') + '</td><td>' + esc([r.country, r.region].filter(Boolean).join(' · ')) + '</td><td>' + esc(r.kind || '') + '</td></tr>';
      }).join('') || '<tr><td colspan="7" class="ec-mute">无结果</td></tr>';
      latestHtml = '<div class="ec-card"><h3>最新检测 · ' + esc(fmtAt(latestExit.at)) + '</h3><table class="ec-table"><thead><tr><th>出口</th><th>协议</th><th>IP</th><th>ASN</th><th>ISP</th><th>地区</th><th>类型</th></tr></thead><tbody>' + rows + '</tbody></table></div>';
    }
    var hist = exits.slice(0, 24).map(function (e,i) {
      var first = (e.rows || []).find(r=>r.route==="proxy" && r.family===4) || {};
      return '<tr><td>' + esc(fmtAt(e.at)) + '</td><td>' + esc(first.ip || (first.error || '—'))+(first.ip && exits[i+1]?.rows?.find(r=>r.route==='proxy'&&r.family===4)?.ip && exits[i+1].rows.find(r=>r.route==='proxy'&&r.family===4).ip!==first.ip?' · 已变化':'') + '</td><td>' + esc(first.country || '') + '</td><td>' + esc(first.isp || '') + '</td></tr>';
    }).join('') || '<tr><td colspan="4" class="ec-mute">暂无历史</td></tr>';
    var histHtml = '<div class="ec-card"><h3>代理 IPv4 历史</h3><table class="ec-table"><thead><tr><th>时间</th><th>IP</th><th>国家</th><th>ISP</th></tr></thead><tbody>' + hist + '</tbody></table></div>';

    var rtc = state.wertc;
    var rtcRows = rtc.results.map(function (r) {
      return '<div class="ec-row"><span>' + esc(r.type) + '</span><span class="' + (r.ok ? 'ec-ok' : 'ec-bad') + '">' + esc(r.msg) + '</span></div>';
    }).join('') || '<div class="ec-mute">尚未测试</div>';
    var rtcHtml = '<div class="ec-card">' +
      '<div class="ec-row"><strong>WebRTC 手动测试</strong><button class="ec-btn" id="ec-rtc"' + (rtc.running ? ' disabled' : '') + '>' + (rtc.running ? '测试中…' : '测试 WebRTC') + '</button></div>' +
      '<div class="ec-mute">将向 Google 公共 STUN（stun.l.google.com:19302）发起连接以检测可能的真实出口地址。需手动点击。</div>' +
      rtcRows +
      '</div>';

    return probeHtml + '<div class="ec-card"><h3>DNS 路径</h3><p>本机递归 DNS 出口 · '+esc(latestExit?.resolver||"尚未识别")+'。路由器 DNS 配置 · '+esc((state.data.resolvers||[]).join('、')||'无')+'。SOCKS5h 测试将域名交给代理解析。浏览器若开启安全 DNS，实际解析路径可能不同，仅凭此处无法判定是否泄漏。</p></div>' + latestHtml + '<div class="ec-grid">' + histHtml + rtcHtml + '</div>';
  }

  function render() {
    if (!state.data) return;
    var body = '';
    if (state.tab === 'quality') body = renderQuality();
    else if (state.tab === 'guardian') body = renderGuardian();
    else if (state.tab === 'traffic') body = renderTraffic();
    else body = renderExit();
    root.innerHTML = '<div class="ec-wrap">' + renderHeader() + '<div class="ec-body">' + body + '</div></div>';
    bind();
  }

  function bind() {
    var r = root.querySelector('#ec-refresh');
    if (r) r.addEventListener('click', function () { fetchData(); });
    root.querySelectorAll('[data-tab]').forEach(function (b) {
      b.addEventListener('click', function () { state.tab = b.getAttribute('data-tab'); render(); });
    });
    root.querySelectorAll('[data-target]').forEach(function (b) {
      b.addEventListener('click', function () { state.target = b.getAttribute('data-target'); render(); });
    });
    var iso = root.querySelector('#ec-isolate');
    if (iso) iso.addEventListener('change', function () { postIsolate(iso.checked); });
    var probe = root.querySelector('#ec-probe');
    if (probe) probe.addEventListener('click', function () { confirmProbe(); });
    var rtcBtn = root.querySelector('#ec-rtc');
    if (rtcBtn) rtcBtn.addEventListener('click', function () { runRtc(); });
  }

  function postForm(path, params) {
    var body = new URLSearchParams();
    body.set('token', TOKEN);
    Object.keys(params || {}).forEach(function (k) { body.set(k, params[k]); });
    return fetch(BASE + path, {
      method: 'POST', credentials: 'same-origin',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body: body.toString()
    }).then(async r=>{if (!r.ok || !(await r.json()).ok) throw Error('操作未完成，请稍后刷新重试');});
  }

  function postIsolate(enabled) {
    postForm('/isolate', { enabled: enabled ? '1' : '0' })
      .then(function () { return fetchData(); })
      .catch(function (e) {render(); window.alert(e.message);});
  }

  function confirmProbe() {
    if (state.probePending) return;
    if (!window.confirm('出口检测将访问 ident.me、ipwho.is 和 whoami.akamai.net 获取出口 IP、ASN 与地区信息，是否继续？')) return;
    state.probePending = true;
    render();
    postForm('/probe', {})
      .then(function () {
        const before=state.data.exits.at(-1)?.at;
        let n=0;
        async function poll(){await fetchData(); if(state.data.exits.at(-1)?.at!==before||++n>=16){state.probePending=false;render();}else setTimeout(poll,3000);}
        setTimeout(poll,3000);
      })
      .catch(function (e) { state.probePending = false; render();window.alert(e.message); });
  }

  function runRtc() {
    if (!window.RTCPeerConnection) {
      state.wertc.results = [{ type: '支持性', ok: false, msg: '浏览器不支持 WebRTC' }];
      render(); return;
    }
    state.wertc.running = true;
    state.wertc.results = [];
    render();
    var found = {}, done = false;
    var pc = new RTCPeerConnection({ iceServers: [{ urls: 'stun:stun.l.google.com:19302' }] });
    function finish(msg, ok) {
      if (done) return; done = true;
      try { pc.close(); } catch (e) {}
      state.wertc.running = false;
      if (msg) state.wertc.results.push({ type: '结果', ok: ok, msg: msg });
      render();
    }
    pc.createDataChannel('ec');
    pc.onicecandidate = function (e) {
      if (!e.candidate) { finish(Object.keys(found).length ? '完成' : '未发现候选地址', Object.keys(found).length > 0); return; }
      var c = e.candidate.candidate || '';
      var ip = e.candidate.address || c.split(/ +/)[4] || '';
      if (ip && !found[ip]) { found[ip] = 1; state.wertc.results.push({ type: '候选 IP', ok: true, msg: ip }); render(); }
    };
    pc.createOffer().then(function (o) { return pc.setLocalDescription(o); }).catch(function (e) { finish('测试失败：' + e.message, false); });
    setTimeout(function () { finish('测试超时', false); }, 6000);
  }

  setInterval(function () { if (!document.hidden && !state.probePending) fetchData(); }, 30000);
  fetchData();
})();
