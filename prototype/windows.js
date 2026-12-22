'use strict';
// 模拟终端中的独立图表窗口。订单和持仓来自同一账户，草稿、周期和确认开关按图表隔离。
const draftsByChart=new Map();
const chartIcon='<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M4 3v12M1.5 7h5v5h-5z" stroke="var(--buy)" fill="var(--buy)"/><path d="M11 1v12M8.5 4h5v5h-5z" stroke="var(--sell)" fill="var(--sell)"/></svg>';
function appendChart(key){
  const button=document.createElement('button');
  button.dataset.chart=key;
  button.setAttribute('aria-controls','chart');
  button.innerHTML=chartIcon+'<span class="code"></span><span class="tf"></span>';
  button.querySelector('.code').textContent=key;
  button.onclick=()=>activateChart(key);
  $('#chartStrip').append(button);
}
for(const key of Object.keys(markets))appendChart(key);
for(const key of commonPeriods){
  const button=document.createElement('button');
  button.dataset.period=key;
  button.textContent=key;
  button.onclick=()=>changePeriod(key);
  $('#periodShortcuts').append(button);
}
for(const key of Object.keys(periods))$('#period').add(new Option(key,key));
$('#period').onchange=e=>changePeriod(e.target.value);
function renderPeriodControls(){
  const selected=period();
  for(const btn of $$('[data-chart]')){
    const key=btn.dataset.chart;
    btn.setAttribute('aria-pressed',key===symbol);
    btn.querySelector('.tf').textContent=chartPeriods[key];
    btn.title=[markets[key].title,key,chartPeriods[key]].filter(Boolean).join(' · ');
  }
  for(const btn of $$('[data-period]'))btn.setAttribute('aria-pressed',btn.dataset.period===selected);
  const more=!commonPeriods.includes(selected);
  $('#period').value=selected;
  $('#periodPicker').classList.toggle('extra',more);
  $('#periodValue').innerHTML=more?selected:'<svg viewBox="0 0 18 18" fill="currentColor"><circle cx="3" cy="9" r="1.4"/><circle cx="9" cy="9" r="1.4"/><circle cx="15" cy="9" r="1.4"/></svg>';
  $('#chartPeriod').textContent=selected;
}
function changePeriod(key){
  if(!Object.hasOwn(periods,key)||key===period())return;
  cancelMarket();
  endLineDrag();
  chartPeriods[symbol]=key;
  renderPeriodControls();
  indicatorSummary();
  renderChart();
  save();
}
function activateChart(next){
  if(next===symbol||!Object.hasOwn(markets,next))return;
  release();
  endLineDrag();
  cancelMarket();
  selection=[];
  draftsByChart.set(symbol,{market:marketFields(),limit:limitFields(),plan:draft,ask});
  symbol=next;
  const state=draftsByChart.get(next);
  ask=state?.ask??true;
  resetMarket(state?.market);
  resetLimit(state?.limit);
  resetPlan(state?.plan);
  loadBreakEven();
  if(!$('#confirmation').hidden)showPage('normal');
  $('#message').hidden=true;
  $('#tradeContent').scrollTop=$('#pendingList').scrollTop=0;
  apply();
  $('#chartStrip [aria-pressed=true]').scrollIntoView({block:'nearest',inline:'nearest'});
}

// 新窗口可以携带任意品种的规格。同一完整代码再次打开时沿用它的图表和仓位。
function openPreviewChart(info,seed=false){
  const key=info.symbol;
  if(!Object.hasOwn(markets,key)){
    if(!addInstrument(info))return false;
    chartPeriods[key]??='M15';
    appendChart(key);
    if(seed)seedChartPositions(markets[key]);
  }
  activateChart(key);
  return true;
}
function seedChartPositions(m){
  const step=Math.max(1,Math.round(m.unit/m.tickSize));
  for(const [side,lots,ticks] of [[1,.10,step*4],[-1,.25,step*2],[1,.05,-step]]){
    const quote=side>0?m.last:m.ask;
    let open=priceOnGrid(quote-side*ticks*m.tickSize,m);
    if(open<=0)open=priceOnGrid(quote+m.tickSize,m);
    const points=side*Math.round((quote-open)*m.factor);
    const cents=Math.sign(points)*amountCents(Math.abs(points),lots,m);
    positions.push({id:nextTicket++,symbol:m.symbol,side,lots,open,cents});
  }
}
const chartDialog=$('#chartDialog');
$('#newChart').onclick=()=>{
  $('#chartForm').reset();
  $('#chartError').hidden=true;
  $('#chartDialog details').open=false;
  chartDialog.showModal();
};
$('#cancelChart').onclick=()=>chartDialog.close();
$('#chartForm').onsubmit=e=>{
  e.preventDefault();
  const key=$('#newSymbol').value.trim(),tickSize=$('#newTick').valueAsNumber;
  const digits=tickSize.toFixed(8).slice(-8).replace(/0+$/,'').length;
  if(key&&openPreviewChart({
    symbol:key,last:$('#newBid').valueAsNumber,ask:$('#newAsk').valueAsNumber,digits,tickSize,
    tickValue:$('#newValue').valueAsNumber,stopsLevel:$('#newStops').valueAsNumber,freezeLevel:$('#newFreeze').valueAsNumber
  },$('#seedPositions').checked)){
    chartDialog.close();
    return;
  }
  $('#chartError').hidden=false;
  $('#chartDialog details').open=true;
  $('#chartError').textContent=key?'请检查报价和合约。Ask 须不低于 Bid，报价须对齐最小跳动。':'请输入完整品种代码。';
};
