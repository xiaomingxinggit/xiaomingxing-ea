'use strict';
function resetData(){
  draftsByChart.clear();
  positions=samplePositions.map(row=>({...row}));
  ask=true;
  selection=[];
  pending=[];
  resetStats();
  resetMarket();resetLimit();
  resetPlan();
}

const matches={long:r=>r.side>0,short:r=>r.side<0,win:r=>r.cents>0,loss:r=>r.cents<0,all:()=>true};
// 只按完整品种代码筛选现有持仓。未成交的模拟挂单单独管理。
const scoped=(action='all')=>positions.filter(r=>r.symbol===symbol&&matches[action](r));
function renderPositions(){
  const rows=scoped(),total=sum(rows),accountView=section==='stats';
  $('#holdingCount').textContent=offline?'—':rows.length;
  for(const [id,value] of [['compactValue',accountView?sum(positions):total],['totalPnl',total],['scopePnl',total]]){
    const el=$('#'+id);
    el.textContent=money(value)+(id==='totalPnl'&&!offline?' USD':'');
    el.className=offline?'':tone(value);
  }
  $('#compactValue').title=(accountView?'全账户':symbol)+'浮动盈亏 (USD)';
  const proposed=renderBreakEven(rows);
  $('#positionsBody').innerHTML=offline||!rows.length?'<tr><td class="empty" colspan="5">'+(offline?'未连接':htmlText(symbol)+' 暂无持仓')+'</td></tr>':rows.map(r=>{
    const levels=[r.sl?'止损 '+px(r.sl,r.symbol):'',r.tp?'止盈 '+px(r.tp,r.symbol):''].filter(Boolean).join(' · ');
    const preview=proposed.has(r)?'<span class="proposedStop">拟推止损 '+px(proposed.get(r))+'</span>':'';
    const details=[levels,preview].filter(Boolean).join(' · ');
    return '<tr data-ticket="'+r.id+'" title="#'+r.id+' '+levels+'"><td class="positionCode">'+htmlText(r.symbol)+'<small>'+px(r.open,r.symbol)+'</small></td>'+
      '<td class="'+tone(r.side)+'">'+(r.side>0?'多':'空')+'</td><td>'+r.lots.toFixed(2)+'</td>'+
      '<td class="'+tone(r.cents)+'">'+money(r.cents)+'</td><td>'+
      '<button class="single" aria-label="模拟平仓 '+htmlText(symbol)+' 订单 '+r.id+'">平仓</button>'+'</td></tr>'+
      (details?'<tr><td class="levels" colspan="5">'+details+'</td></tr>':'');
  }).join('');
  $('#scopeCurrent').textContent='仅 '+symbol;
  $('#targetInfo').textContent=offline?'未连接':rows.length+' 笔 · '+lots(rows)+' 手';
  $$('[data-action]').forEach(button=>{
    const matched=scoped(button.dataset.action),out=button.querySelector('output');
    out.textContent=offline?'—':matched.length+' 笔　'+money(sum(matched));
    out.className=offline?'':tone(sum(matched));
    button.disabled=offline||!matched.length;
  });
  $('#closeAll').disabled=offline||!rows.length;
  $('#closeAll').textContent=offline?'模拟断线':rows.length?'平掉 '+symbol+' 全部 '+rows.length+' 笔':'暂无 '+symbol+' 持仓';
  $('#ask').checked=ask;
}
function renderAccount(){
  $('#chartSymbol').textContent=[symbol,markets[symbol].title].filter(Boolean).join(' · ');
  $('#chartSymbol').title=symbol;
  $('#currentPrice').textContent=offline?'未连接':px(markets[symbol].last);
  renderPeriodControls();
  renderStats();
  renderPositions();
  renderMarket();renderLimit();indicatorSummary();
  renderPlan();
}
function requestClose(rows,label){
  if(offline||!rows.length||!rows.every(r=>r.symbol===symbol&&positions.includes(r)))return;
  selection=rows;
  if(!ask){executeClose();return}
  const details=[['操作',label],['品种',symbol],['持仓',rows.length+' 笔 · '+lots(rows)+' 手'],['模拟结算盈亏',money(sum(rows))+' USD'],['持仓编号',rows.map(r=>'#'+r.id).join('，')]];
  $('#confirmDetails').innerHTML=details.map(([k,v],i)=>'<div class="pair"><span class="muted">'+k+'</span><b class="'+(i===3?tone(sum(rows)):'')+'">'+htmlText(v)+'</b></div>').join('');
  showPage('confirmation');
  $('#cancelClose').focus();
}
function executeClose(){
  const chosen=scoped().filter(r=>selection.includes(r));
  if(!chosen.length||offline||chosen.length!==selection.length){showPage('normal');return}
  const m=markets[symbol],ts=Date.now();
  history.push(...chosen.map(r=>({...r,ts,close:r.side>0?m.last:m.ask})));
  positions=positions.filter(r=>!chosen.includes(r));
  showPage('normal');
  renderAccount();
  notify('已模拟平仓 '+symbol+' '+chosen.length+' 笔 · '+money(sum(chosen))+' USD');
}

function showPage(id){
  cancelMarket();
  endLineDrag();
  for(const key of ['normal','settings','confirmation'])$('#'+key).hidden=key!==id;
  if(id!=='confirmation'){selection=[];$('#confirmDetails').replaceChildren()}
  $('#message').hidden=true;
  $('#'+id).scrollTop=0;
  renderPlan();
  drawChart();
}
function switchTab(target){
  cancelMarket();
  endLineDrag();
  if($('#'+target+'Tab').dataset.tab){
    tab=target;
    section='trade';
  }else section=target;
  for(const id of ['stats','trade','indicators','quick'])$('#'+id+'Page').hidden=section!==id;
  $('#chartBar').hidden=!['trade','quick'].includes(section);
  for(const btn of $$('.tabs button, #tradeTabs button')){
    const active=btn.dataset.tab?tab===btn.dataset.tab:btn.id===section+'Tab';
    btn.classList.toggle('active',active);
    btn.setAttribute('aria-pressed',active);
    if(btn.dataset.tab)$('#'+btn.dataset.tab+'Page').hidden=!active;
  }
  $('#ordersPage').hidden=!['limit','plan','orders'].includes(tab);
  $('#ordersPage').classList.toggle('standalone',tab==='orders');
  const page=section==='trade'?$('#tradeContent'):$('#'+section+'Page');
  page.scrollTop=0;
  $('#message').hidden=true;
  renderAccount();
  drawChart();
  reposition();
}
$$('.tabs button, #tradeTabs button').forEach(btn=>btn.onclick=()=>switchTab(btn.dataset.tab||btn.id.slice(0,-3)));
$('#positionsBody').onclick=e=>{
  const btn=e.target.closest('.single');
  if(btn){
    const row=scoped().find(p=>p.id===Number(btn.closest('tr').dataset.ticket));
    if(row)requestClose([row],'单笔平仓 · '+(row.side>0?'多单':'空单'));
  }
};
$$('[data-action]').forEach(btn=>btn.onclick=()=>requestClose(scoped(btn.dataset.action),btn.querySelector('span').textContent));
$('#closeAll').onclick=()=>requestClose(scoped(),'平当前品种');
$('#confirmClose').onclick=executeClose;
$$('.back').forEach(btn=>btn.onclick=()=>showPage('normal'));
$('#ask').onchange=e=>{ask=e.target.checked;notify(ask?'已开启平仓确认':'单击将直接模拟平仓')};
$('#resetDemo').onclick=()=>{
  offline=false;
  resetData();
  showPage('normal');
  apply();
  notify('已重置模拟账户与挂单');
};
$('#preferences').onclick=()=>{
  if(folded)fold(false);
  showPage($('#settings').hidden?'settings':'normal');
};
function themeSample(key){
  const prices=[23,19,13,16,21,17,10,6,11,15,9];
  const candles=prices.slice(1).map((end,i)=>{
    const start=prices[i],x=i*7+5,top=Math.min(start,end),height=Math.abs(start-end);
    const ink=end<start?'var(--buy)':'var(--sell)';
    const fill=key==='classic'&&end<start?'var(--chart)':ink;
    return '<g stroke="'+ink+'"><path d="M'+x+' '+(top-3)+'v'+(height+6)+'"/>'+
      '<rect x="'+(x-1.5)+'" y="'+top+'" width="3" height="'+height+'" fill="'+fill+'"/></g>';
  }).join('');
  return '<svg aria-hidden="true" data-theme="'+key+'" viewBox="0 0 73 29">'+
    '<path d="M0 25 Q20 11 29 17 T52 11 T73 13" fill="none" stroke="var(--ma-fast)" opacity=".8"/>'+
    candles+'</svg>';
}
$('.themes').innerHTML=themeOrder.map(key=>
  '<button data-palette="'+key+'">'+themeSample(key)+themes[key]+'</button>').join('');
function nextTheme(){
  return themeOrder[(themeOrder.indexOf(prefs.theme)+1)%themeOrder.length];
}
function applyTheme(key){
  if(!Object.hasOwn(themes,key))key=defaults.theme;
  prefs.theme=key;
  document.documentElement.dataset.theme=key;
  $('#activeTheme').textContent=themes[key];
  $('#cycleTheme').title='当前为'+themes[key]+'，点击切换到'+themes[nextTheme()];
  $$('.themes button').forEach(btn=>btn.setAttribute('aria-pressed',btn.dataset.palette===key));
}
function chooseTheme(key){
  applyTheme(key);
  indicatorSummary();drawChart();
  save();
}
function apply(){
  const html=document.documentElement;
  applyTheme(prefs.theme);
  html.dataset.reverse=prefs.reverse;
  html.dataset.large=prefs.large;
  for(const key of Object.keys(defaults))if(typeof defaults[key]==='boolean')$('#'+key).checked=prefs[key];
  $('#offline').checked=offline;
  $('#demoTag').textContent=offline?'断线':'模拟';
  renderAccount();renderChart();
}
$$('[data-palette]').forEach(btn=>btn.onclick=()=>chooseTheme(btn.dataset.palette));
$('#cycleTheme').onclick=()=>chooseTheme(nextTheme());
for(const key of Object.keys(defaults))if(typeof defaults[key]==='boolean'){
  $('#'+key).onchange=e=>{prefs[key]=e.target.checked;apply();save()};
}
$('#offline').onchange=e=>{offline=e.target.checked;selection=[];cancelMarket();apply()};
$('#defaults').onclick=()=>{
  prefs={...defaults};
  placed=false;
  apply();save();reposition();
};

// 仅在标题栏发起拖动，面板伸展、图表缩小时重新约束边界。
let placed=false,drag=null;
const grip=$('#grip');
function place(x,y){
  const ruler=innerWidth<660?56:62;
  const limitX=Math.max(0,innerWidth-panel.offsetWidth-4-(innerWidth>panel.offsetWidth+ruler+16?ruler:0));
  const limitY=Math.max(0,chart.clientHeight-panel.offsetHeight-24);
  x=Math.min(limitX,Math.max(0,x));y=Math.min(limitY,Math.max(0,y));
  const box=$('#nativeQuote').getBoundingClientRect();
  if(box.width&&x<box.right+6&&y<box.bottom+6){
    if(box.right+6<=limitX&&(box.bottom+6>limitY||box.right-x<box.bottom-y)) x=box.right+6;
    else y=Math.min(limitY,box.bottom+6);
  }
  panel.style.left=x+'px';panel.style.top=y+'px';
}
function reposition(){
  if(!placed&&innerWidth<=660&&!folded)place(7,chart.clientHeight-panel.offsetHeight-25);
  else if(placed)place(panel.offsetLeft,panel.offsetTop);
  else place(innerWidth<660?7:12,$('#nativeQuote').offsetHeight?(innerWidth<660?86:108):34);
}
$('#brokerToggle').onclick=()=>{
  const quote=$('#nativeQuote');quote.hidden=!quote.hidden;
  $('#brokerToggle').textContent=quote.hidden?'▾':'▴';reposition();
};
grip.onpointerdown=e=>{
  if(e.button!==0||e.target.closest('button')||drag)return;
  drag={id:e.pointerId,dx:e.clientX-panel.offsetLeft,dy:e.clientY-panel.offsetTop};
  grip.setPointerCapture(e.pointerId);grip.classList.add('dragging');
};
grip.onpointermove=e=>{
  if(!drag||e.pointerId!==drag.id)return;
  placed=true;place(e.clientX-drag.dx,e.clientY-drag.dy);
};
function release(){
  if(drag&&grip.hasPointerCapture(drag.id))grip.releasePointerCapture(drag.id);
  drag=null;grip.classList.remove('dragging');
}
grip.onlostpointercapture=grip.onpointercancel=grip.onpointerup=release;
window.addEventListener('blur',release);
function fold(value){
  cancelMarket();
  panel.classList.toggle('folded',value);
  folded=value;
  if(folded&&!$('#confirmation').hidden)showPage('normal');
  $('#body').hidden=value;$('#compactValue').hidden=!value;
  $('#cycleTheme').hidden=value;
  $('#collapse').innerHTML=icon(value?'plus':'minus');
  $('#collapse').title=value?'展开面板':'折叠面板';
  $('#collapse').setAttribute('aria-label',$('#collapse').title);
  renderPlan();
  drawChart();
  reposition();
}
$('#collapse').onclick=()=>fold(!folded);
grip.ondblclick=e=>{if(!e.target.closest('button'))fold(!folded)};
document.onkeydown=e=>{
  if(e.key!=='Escape'||chartDialog.open)return;
  if(drag)release();else if(lineDrag)endLineDrag();else showPage('normal');
};
loadBreakEven();resetData();apply();switchTab('stats');fold(false);
new ResizeObserver(reposition).observe(panel);
window.onresize=()=>{release();endLineDrag();reposition();drawChart()};
setInterval(tick,1000);
