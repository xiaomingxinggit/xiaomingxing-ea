// 离线对冲账户，每笔成交独立。止损止盈距离以入场价为基准，空字段表示不设置。
const {resetMarket,cancelMarket,renderMarket,marketFields}=(()=>{
  const volume=$('#marketVolume'),stop=$('#marketSL'),take=$('#marketTP');
  let pending=null;
  const points=()=>markets[symbol].factor;
  const spread=()=>Math.round((markets[symbol].ask-markets[symbol].last)*points());
  function validate(){
    if(offline)return '模拟断线，市价交易不可用。';
    if(!volume.validity.valid||!volume.value)return '手数范围为 0.01 至 100，以 0.01 为步长。';
    if(!stop.validity.valid||!take.validity.valid)return '请输入正整数点数，或留空。';
    if(stop.value&&Number(stop.value)<=spread())return '止损距离需大于当前点差 '+spread()+' 点。';
    const m=markets[symbol];
    if([stop,take].some(input=>Number(input.value)%m.tickPoints!==0))return '止损和止盈须按 '+m.tickPoints+' 点的倍数填写。';
    if(stop.value&&Number(stop.value)-spread()<m.stopsLevel||take.value&&Number(take.value)+spread()<m.stopsLevel)return '距离小于本品种最小止损距离。';
    if(Number(stop.value)>=Math.round(m.ask*points())||Number(take.value)>=Math.round(m.last*points()))return '距离过大，止损和止盈价须大于零。';
    return '';
  }
  function cancelMarket(){
    pending=null;
    $('#marketForm').hidden=false;
    $('#marketCheck').hidden=true;
    $('#orderDetails').replaceChildren();
    $('#breakEven').hidden=false;
  }
  function marketFields(){
    return {qty:volume.value,sl:stop.value,tp:take.value,ask:$('#marketAsk').checked};
  }
  function resetMarket(saved){
    cancelMarket();
    volume.value=saved?.qty??(symbol.toUpperCase()==='XAUUSDC'?'1.00':'0.10');
    stop.value=saved?.sl??'';
    take.value=saved?.tp??'';
    $('#marketAsk').checked=saved?.ask??true;
  }
  function renderMarket(){
    const m=markets[symbol],rows=scoped(),error=validate();
    if(pending&&(error||pending.symbol!==symbol))cancelMarket();
    $('#marketSpread').textContent=offline?'未连接':'点差 '+spread()+' 点';
    $('#sellMarket strong').textContent=offline?'—':m.last.toFixed(m.digits);
    $('#buyMarket strong').textContent=offline?'—':m.ask.toFixed(m.digits);
    $('#marketError').textContent=error;
    $('#marketError').hidden=!error;
    $('#buyMarket').disabled=$('#sellMarket').disabled=!!error;
    for(const btn of $$('[data-lot]'))btn.setAttribute('aria-pressed',Number(volume.value)===Number(btn.dataset.lot));
    $('#marketSummary span').textContent=offline?'当前品种未连接':'本品种 '+rows.length+' 笔 · '+lots(rows)+' 手';
    const net=$('#marketSummary b');
    net.className=offline?'':tone(sum(rows));
    net.textContent=money(sum(rows))+' USD';
  }
  function execute(){
    if(!pending||pending.symbol!==symbol||validate()){cancelMarket();return}
    const row={...pending,id:nextTicket++};
    positions.push(row);
    cancelMarket();renderAccount();
    notify('模拟成交 '+symbol+(row.side===1?' 买入 ':' 卖出 ')+row.lots.toFixed(2)+' 手');
  }
  function request(side){
    if(validate()||pending)return;
    const m=markets[symbol],open=side===1?m.ask:m.last,lots=Number(volume.value);
    const price=delta=>(Math.round(open*points())+side*delta)/points();
    const sl=stop.value?price(-Number(stop.value)):null,tp=take.value?price(Number(take.value)):null;
    const cents=-amountCents(spread(),lots,m);
    pending={symbol,side,lots,open,cents,sl,tp};
    if(!$('#marketAsk').checked){execute();return}
    const f=n=>n?n.toFixed(m.digits):'未设置';
    const lines=[['品种',symbol],['方向',side===1?'市价买入':'市价卖出'],['报价',f(open)],['手数',lots.toFixed(2)],['止损价',f(sl)],['止盈价',f(tp)],['预计初始浮亏',money(cents)+' USD']];
    $('#orderDetails').innerHTML=lines.map(([key,v])=>'<div class="pair"><span class="muted">'+key+'</span><b>'+htmlText(v)+'</b></div>').join('');
    $('#breakEven').hidden=true;
    $('#marketForm').hidden=true;$('#marketCheck').hidden=false;$('#cancelMarket').focus();
  }
  for(const el of [volume,stop,take])el.oninput=renderMarket;
  for(const btn of $$('[data-lot]'))btn.onclick=()=>{volume.value=Number(btn.dataset.lot).toFixed(2);renderMarket()};
  function step(n){
    volume.value=(Math.min(10000,Math.max(1,Math.round(Number(volume.value)*100)+n))/100).toFixed(2);
    renderMarket();
  }
  $('#lessLots').onclick=()=>step(-1);$('#moreLots').onclick=()=>step(1);
  $('#sellMarket').onclick=()=>request(-1);$('#buyMarket').onclick=()=>request(1);
  $('#cancelMarket').onclick=cancelMarket;$('#confirmMarket').onclick=execute;
  return {resetMarket,cancelMarket,renderMarket,marketFields};
})();
