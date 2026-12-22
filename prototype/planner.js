'use strict';
// 仅用于图表交互预览。模拟挂单和持仓分别存放，不会触发成交。
let draft=null,pending=[],pendingId=900,lineDrag=null;
const levels=['entry','sl','tp'];
const rounded=value=>priceOnGrid(value,markets[symbol]);
const priceText=value=>value==null?'—':value.toFixed(markets[symbol].digits);
const bySymbol=()=>pending.filter(order=>order.symbol===symbol);
function resetPlan(saved){
  const m=markets[symbol],distance=2.5*m.unit;
  draft=saved===undefined?{symbol,qty:.10,entry:rounded(m.last-distance),sl:rounded(m.last-2*distance),tp:rounded(m.last+distance)}:saved;
  for(const key of levels)$('#'+key).step=m.tickSize;
  if(draft)writeFields();
}
function writeFields(){
  for(const key of levels)$('#'+key).value=Number.isFinite(draft[key])?priceText(draft[key]):'';
  $('#qty').value=Number.isFinite(draft.qty)?draft.qty.toFixed(2):'';
}
function checkPlan(){
  const {entry,sl,tp,qty}=draft,m=markets[symbol];
  const long=sl<entry&&entry<tp,short=tp<entry&&entry<sl;
  const type=long?'限价买入 · Buy Limit':short?'限价卖出 · Sell Limit':'等待有效价位';
  let warning='';
  if(offline)warning='模拟断线，暂时无法挂单。';
  else if(levels.some(key=>!$('#'+key).validity.valid||!(draft[key]>0&&draft[key]<=m.last*5)))warning='请按当前品种的报价精度填写有效价格。';
  else if(!long&&!short)warning='入场价应在止盈与止损之间，三个价格不能相同。';
  else if(long&&entry>=m.ask)warning='限价买入须低于当前买价 '+priceText(m.ask)+'，请下移入场线。';
  else if(short&&entry<=m.last)warning='限价卖出须高于当前卖价 '+priceText(m.last)+'，请上移入场线。';
  else if(!$('#qty').validity.valid||!Number.isFinite(qty)||qty<=0)warning='模拟手数范围为 0.01 到 100，步长 0.01。';
  return {type,side:long?1:short?-1:0,warning};
}
function renderPlan(){
  const active=planning();
  $('#chart').classList.toggle('editing',active);
  $('#drawing').hidden=!active;
  $('#editor').hidden=!draft;
  $('#newPlan').hidden=!!draft;
  $('#newPlan').disabled=offline;
  const orders=bySymbol();
  $('#ordersCount').textContent=offline?'—':orders.length;
  $('#pendingCount').textContent=offline?'—':orders.length;
  $('#pendingList').innerHTML=offline?'<p>未连接</p>':!orders.length&&tab==='orders'?'<p>'+htmlText(symbol)+' 暂无挂单</p>':orders.map(r=>
    '<div class="order"><div class="pair"><b>'+htmlText(r.symbol)+' · '+(r.side>0?'买限价':'卖限价')+' '+r.qty.toFixed(2)+' 手</b>'+
    '<button data-cancel="'+r.id+'">撤单</button></div><small class="muted">入场 '+priceText(r.entry)+'　止损 '+priceText(r.sl)+'　止盈 '+priceText(r.tp)+'</small></div>').join('');
  if(draft)renderEstimate();
}
function renderEstimate(){
  const {side,type,warning}=checkPlan();
  const {qty,entry,tp,sl}=draft;
  // 先转成整数报价点和百分手，避免半美分附近因二进制浮点误差少算一分。
  const m=markets[symbol],factor=10**m.digits,points=n=>Math.round(n*factor);
  const loss=Math.abs(points(entry)-points(sl)),gain=Math.abs(points(tp)-points(entry));
  const valid=side&&Number.isFinite(qty)&&qty>0&&$('#qty').validity.valid&&!offline;
  const ratio=side&&loss?(gain/loss).toFixed(2):'—';
  $('#orderType').textContent=type;
  $('#orderType').className=tone(side);
  $('#ratio').textContent=side?'1 : '+ratio:'—';
  $('.profitBar').hidden=!side;
  $('.profitBar i').style.width=(side?loss/(loss+gain)*100:0)+'%';
  $('#loss').textContent=valid?money(-amountCents(loss,qty,m)):'—';
  $('#gain').textContent=valid?money(amountCents(gain,qty,m)):'—';
  $('#planHint').textContent=warning;
  $('#planHint').hidden=!warning;
  $('#submitPlan').textContent=side?'模拟'+(side>0?'限价买入':'限价卖出')+'　'+symbol:'请调整价位';
  $('#placeLimit').disabled=$('#submitPlan').disabled=!!warning;
  $('#placeLimit').title=warning||'确认模拟'+type+' '+symbol;
  $('#entryLine span').textContent=(side>0?'多单':side<0?'空单':'入场')+'  '+priceText(entry)+(side?'　1 : '+ratio:'');
  $('#slLine span').textContent='止损　'+priceText(sl)+(valid?'　'+$('#loss').textContent:'');
  $('#tpLine span').textContent='止盈　'+priceText(tp)+(valid?'　'+$('#gain').textContent:'');
}
function planBounds(){
  const m=markets[symbol],range=7*m.unit;
  return [m.last-range,m.last+range,...levels.map(k=>draft[k]).filter(n=>n>0&&n<=m.last*5)];
}
function positionDrawing(){
  const order=bySymbol()[0],marker=$('#orderMarker');
  marker.hidden=planning()||!order||offline||section!=='trade'||$('#normal').hidden;
  marker.replaceChildren();
  if(!marker.hidden){
    const y=scale.y(order.entry);
    marker.hidden=y<26||y>scale.bottom;
    marker.style.top=y+'px';
    marker.innerHTML='<span>'+htmlText(symbol)+' '+(order.side>0?'Buy':'Sell')+' Limit　'+priceText(order.entry)+' · 模拟</span>';
  }
  if(!planning())return;
  const y=scale.y(draft.entry);
  const valid=levels.every(key=>draft[key]>0&&draft[key]<=markets[symbol].last*5);
  $('#drawing').hidden=!valid;
  if(!valid)return;
  for(const key of levels){
    const line=$('#'+key+'Line'),at=scale.y(draft[key]);
    line.style.top=at+'px';
    line.setAttribute('aria-valuenow',draft[key]);
    line.setAttribute('aria-valuetext',line.textContent);
    line.setAttribute('aria-valuemin','0');
    line.setAttribute('aria-valuemax',markets[symbol].last*5);
    if(key==='entry')continue;
    const zone=$(key==='sl'?'#riskZone':'#rewardZone');
    zone.style.top=Math.min(y,at)+'px';
    zone.style.height=Math.abs(at-y)+'px';
    const direction=at===y?(key==='sl'?1:-1):Math.sign(at-y);
    line.querySelector('span').style.transform='translateY('+direction*Math.max(0,32-Math.abs(at-y))+'px)';
  }
  $('#placeLimit').style.top=y+'px';
}
function moveLevel(key,price,start){
  const m=markets[symbol];
  draft={...start,[key]:rounded(price)};
  // 拖入场线时保持盈亏距离，穿过报价区则切换限价方向。
  if(key==='entry'){
    const side=price<m.last?1:price>m.ask?-1:Math.sign(start.entry-start.sl);
    draft.sl=rounded(price-side*Math.abs(start.sl-start.entry));
    draft.tp=rounded(price+side*Math.abs(start.tp-start.entry));
  }else{
    const other=key==='tp'?'sl':'tp';
    if((price-start.entry)*(start[other]-start.entry)>0)draft[other]=rounded(2*start.entry-start[other]);
  }
  writeFields();
  renderEstimate();
  positionDrawing();
}
function endLineDrag(){
  if(!lineDrag)return;
  const {line,id}=lineDrag;
  lineDrag=null;
  if(line.hasPointerCapture(id))line.releasePointerCapture(id);
  drawChart();
}
for(const line of $$('.level')){
  const key=line.dataset.level;
  line.onpointerdown=e=>{
    if(e.button!==0||!planning()||lineDrag)return;
    lineDrag={line,id:e.pointerId,y:e.clientY,start:{...draft}};
    line.setPointerCapture(e.pointerId);
    e.preventDefault();
  };
  line.onpointermove=e=>{
    if(!lineDrag||e.pointerId!==lineDrag.id)return;
    const {start,y}=lineDrag;
    const at=Math.max(25,Math.min(scale.bottom,scale.y(start[key])+e.clientY-y));
    moveLevel(key,start[key]+(scale.y(start[key])-at)*scale.step,start);
  };
  line.onpointerup=line.onpointercancel=line.onlostpointercapture=endLineDrag;
  line.onkeydown=e=>{
    if(!['ArrowUp','ArrowDown'].includes(e.key))return;
    e.preventDefault();
    moveLevel(key,draft[key]+(e.key==='ArrowUp'?1:-1)*(e.shiftKey?10:1)*markets[symbol].tickSize,draft);
    drawChart();
  };
}
window.addEventListener('blur',endLineDrag);
for(const key of [...levels,'qty']){
  $('#'+key).oninput=e=>{
    draft[key]=e.target.valueAsNumber;
    renderEstimate();
    positionDrawing();
  };
  $('#'+key).onchange=()=>drawChart();
}
$('#newPlan').onclick=$('#resetPlan').onclick=()=>{resetPlan();renderPlan();drawChart()};
$('#flipPlan').onclick=()=>{
  const m=markets[symbol];
  for(const key of levels)draft[key]=rounded(m.ask+m.last-draft[key]);
  writeFields();renderPlan();drawChart();
};
$('#placeLimit').onclick=$('#submitPlan').onclick=()=>{
  if(!planning()||lineDrag||symbol!==draft.symbol)return;
  const {side,warning}=checkPlan();
  if(warning)return;
  addLimit({...draft,side});
};
function addLimit(order){
  if(offline||order.symbol!==symbol||section!=='trade')return;
  pending.unshift({...order,id:++pendingId});
  if(tab==='plan')draft=null;
  renderPlan();drawChart();
  $('#pendingList').scrollTop=0;
  notify(symbol+' 模拟限价单已挂出，尚未成交');
}
function editOnChart(order){
  if(offline||order.symbol!==symbol)return;
  draft={...order};
  writeFields();
  switchTab('plan');
}
$('#pendingList').onclick=e=>{
  const btn=e.target.closest('[data-cancel]');
  if(!btn||offline)return;
  const order=bySymbol().find(o=>o.id===Number(btn.dataset.cancel));
  if(!order)return;
  pending=pending.filter(o=>o!==order);
  renderPlan();drawChart();notify('已撤销模拟挂单');
};
