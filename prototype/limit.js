'use strict';
// 限价表单仅编辑本地模拟数据，只有设置了完整止损止盈的计划才能转到图上。
const {resetLimit,renderLimit,limitFields}=(()=>{
  const entryField=$('#limitEntry'),qtyField=$('#limitQty'),stop=$('#limitSL'),target=$('#limitTP');
  const prices=[entryField,stop,target];
  let side=1,edited=false;
  function example(){
    const m=markets[symbol];
    entryField.value=priceOnGrid(m.last-side*2.5*m.unit,m).toFixed(m.digits);
  }
  function limitFields(){
    return {side,edited,entry:entryField.value,qty:qtyField.value,sl:stop.value,tp:target.value};
  }
  function resetLimit(saved){
    const m=markets[symbol];
    side=saved?.side??1;
    edited=saved?.edited??false;
    for(const input of prices)input.min=input.step=m.tickSize;
    if(saved)entryField.value=saved.entry;
    else example();
    qtyField.value=saved?.qty??'0.10';
    stop.value=saved?.sl??'';
    target.value=saved?.tp??'';
    renderLimit();
  }
  function read(){
    const optional=input=>input.value===''?null:input.valueAsNumber;
    return {symbol,side,entry:entryField.valueAsNumber,qty:qtyField.valueAsNumber,sl:optional(stop),tp:optional(target)};
  }
  function validate({entry,sl,tp}){
    const m=markets[symbol];
    if(offline)return '模拟断线，暂时无法挂单。';
    if(prices.some(el=>!el.validity.valid||el.valueAsNumber>m.last*5))return '请输入有效价格，最小跳动为 '+m.tickSize+'。';
    if(!qtyField.validity.valid)return '手数范围为 0.01 到 100，步长 0.01。';
    if(side>0&&entry>=m.ask)return '限价买入的挂单价需低于当前 Ask。';
    if(side<0&&entry<=m.last)return '限价卖出的挂单价需高于当前 Bid。';
    if(sl!==null&&side*(entry-sl)<=0)return '止损价需'+(side>0?'低于':'高于')+'挂单价。';
    if(tp!==null&&side*(tp-entry)<=0)return '止盈价需'+(side>0?'高于':'低于')+'挂单价。';
    return '';
  }
  function renderLimit(){
    const m=markets[symbol],order=read(),warning=validate(order);
    const quote=n=>offline?'—':n.toFixed(m.digits);
    $('#limitBuy span').textContent='Ask '+quote(m.ask);
    $('#limitSell span').textContent='Bid '+quote(m.last);
    $('#limitBuy').setAttribute('aria-pressed',side>0);
    $('#limitSell').setAttribute('aria-pressed',side<0);
    $('#submitLimit').textContent=side>0?'模拟限价买入':'模拟限价卖出';
    $('#submitLimit').disabled=!!warning;
    const incomplete=order.sl===null||order.tp===null;
    $('#limitChart').disabled=!!warning||incomplete;
    $('#limitChart').title=incomplete?'需填写止损价和止盈价':'';
    $('#limitHint').textContent=warning;
    $('#limitHint').hidden=!warning;
  }
  function changeSide(next){
    side=next;
    if(!edited)example();
    renderLimit();
  }
  $('#limitBuy').onclick=()=>changeSide(1);
  $('#limitSell').onclick=()=>changeSide(-1);
  for(const input of [...prices,qtyField])input.oninput=()=>{
    if(input!==qtyField)edited=true;
    renderLimit();
  };
  $('#submitLimit').onclick=()=>{
    const order=read();
    if(!validate(order))addLimit(order);
  };
  $('#limitChart').onclick=()=>{
    const order=read();
    if(!validate(order)&&order.sl!==null&&order.tp!==null)editOnChart(order);
  };
  return {resetLimit,renderLimit,limitFields};
})();
