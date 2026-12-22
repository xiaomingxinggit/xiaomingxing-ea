'use strict';
// 仅计算当前模拟持仓的保护价。目标是每笔的毛利，跳值按每手、每跳的 USD 给出。
function protectiveStop(row,targetCents,m){
  const {side,lots,open,sl,tp}=row;
  if(!m||row.symbol!==m.symbol||![1,-1].includes(side)||!(lots>0&&open>0)||
     ![lots,open,sl??0,tp??0].every(Number.isFinite)||!Number.isSafeInteger(targetCents)||targetCents<0){
    return {reason:'数据无效'};
  }
  const points=price=>Math.round(price*m.factor);
  const quote=points(side>0?m.last:m.ask);
  // 入场均价可能不在最小跳动上。以最近的报价格为基准，向盈利一侧取整。
  const baseTick=Math.round(open/m.tickSize);
  const aligned=open===baseTick*m.tickPoints/m.factor;
  const offset=aligned?0:(open*m.factor-baseTick*m.tickPoints)/m.tickPoints;
  const gain=targetCents/(lots*100*m.tickValue);
  const ticks=side*offset+gain;
  // 入场价已对齐时，误差只来自跳数的除法，不能用绝对报价放大容差。
  const tolerance=Number.EPSILON*8*Math.max(Math.abs(ticks),aligned?0:baseTick);
  const rounded=Math.ceil(ticks-tolerance);
  const stop=(baseTick+side*rounded)*m.tickPoints;
  if(!Number.isSafeInteger(stop)||stop<=0)return {reason:'超出报价'};
  if(sl>0&&side*(points(sl)-stop)>=0)return {reason:'已保护'};
  const distance=side*(quote-stop);
  if(distance<=0)return {reason:'浮盈不足'};
  if(distance<m.stopsLevel)return {reason:'距离不足'};
  if(m.freezeLevel>0&&(distance<=m.freezeLevel||
     [sl,tp].some(p=>p>0&&Math.abs(points(p)-quote)<=m.freezeLevel)))return {reason:'冻结中'};
  if(tp>0&&side*(points(tp)-stop)<=0)return {reason:'止盈冲突'};
  return {sl:stop/m.factor};
}

const {loadBreakEven,renderBreakEven}=(()=>{
  const input=$('#beAmount'),button=$('#beApply'),status=$('#beSummary');
  const sessionAmounts=new Map();
  const storage=()=>'xmx-preview-breakeven-1:'+symbol;
  function amount(){
    const value=input.valueAsNumber,cents=Math.round(value*100);
    return input.validity.valid&&Number.isSafeInteger(cents)&&cents>=0?cents:null;
  }
  function loadBreakEven(){
    if(sessionAmounts.has(symbol)){
      input.value=(sessionAmounts.get(symbol)/100).toFixed(2);
      return;
    }
    input.value='1.00';
    try{
      const saved=localStorage.getItem(storage());
      if(saved!==null&&/^\d+$/.test(saved)&&Number.isSafeInteger(Number(saved)))input.value=(Number(saved)/100).toFixed(2);
    }catch{}
  }
  function plan(rows){
    const cents=amount(),changes=new Map(),skips=new Map();
    const error=offline?'模拟断线':cents===null?'金额须为非负数，最多两位小数':!rows.length?'本品种暂无持仓':'';
    if(!error){
      for(const row of rows){
        const result=protectiveStop(row,cents,markets[symbol]);
        if(result.reason)skips.set(result.reason,(skips.get(result.reason)||0)+1);
        else changes.set(row,result.sl);
      }
    }
    return {error,changes,skips};
  }
  function describe(result,applied=false){
    const counts=Array.from(result.skips,([name,n])=>name+' '+n+' 笔');
    if(result.changes.size)counts.unshift((applied?'已推 ':'可推 ')+result.changes.size+' 笔');
    status.textContent=result.error||counts.join(' · ');
    status.title=status.textContent;
    status.className=amount()===null?'invalid':applied?'done':'';
  }
  function renderBreakEven(rows){
    const result=plan(rows);
    input.disabled=offline;
    input.setAttribute('aria-invalid',amount()===null);
    button.disabled=!result.changes.size;
    describe(result);
    return result.changes;
  }
  input.oninput=()=>{
    const cents=amount();
    if(cents!==null){
      sessionAmounts.set(symbol,cents);
      try{localStorage.setItem(storage(),String(cents))}catch{}
    }
    $('#message').hidden=true;
    renderPositions();
  };
  input.onblur=()=>{if(amount()!==null)input.value=(amount()/100).toFixed(2)};
  button.onclick=()=>{
    if(offline||folded||section!=='trade'||$('#normal').hidden||$('#breakEven').hidden)return;
    const result=plan(scoped());
    if(!result.changes.size){renderBreakEven(scoped());return}
    $('#message').hidden=true;
    positions=positions.map(row=>result.changes.has(row)?{...row,sl:result.changes.get(row)}:row);
    renderPositions();
    describe(result,true);
  };
  return {loadBreakEven,renderBreakEven};
})();
