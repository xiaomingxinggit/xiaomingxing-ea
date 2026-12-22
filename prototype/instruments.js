'use strict';
// 模拟终端提供完整品种代码和合约规格。每手每跳的盈亏统一用 USD 表示。
const markets=Object.create(null);
function addInstrument(data){
  const {symbol:key,last,ask,digits,tickSize,tickValue,stopsLevel=0,freezeLevel=0}=data;
  if(typeof key!=='string'||!key.trim()||Object.hasOwn(markets,key))return false;
  if(!Number.isInteger(digits)||digits<0||digits>8||!(last>0&&ask>=last))return false;
  if(!(tickValue>0&&Number.isFinite(tickValue)&&tickSize>0))return false;
  if(![stopsLevel,freezeLevel].every(n=>Number.isSafeInteger(n)&&n>=0))return false;
  const factor=10**digits,tickPoints=Math.round(tickSize*factor);
  if(!tickPoints||![last,ask,tickSize].every(p=>{
    const points=Math.round(p*factor);
    return Number.isSafeInteger(points)&&points>0&&points%tickPoints===0&&Math.abs(p*factor-points)<1e-6;
  }))return false;
  const unit=Math.max(1,Math.round(last*.001/tickSize))*tickSize;
  markets[key]=Object.freeze({unit,delta:unit*10,stopsLevel,freezeLevel,...data,factor,tickPoints});
  return true;
}
function priceOnGrid(price,m){
  return Math.round(price/m.tickSize)*m.tickPoints/m.factor;
}
function amountCents(points,volume,m){
  return Math.round(points*Math.round(volume*100)*m.tickValue/m.tickPoints);
}
function htmlText(value){
  return String(value).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;')
    .replaceAll('"','&quot;').replaceAll("'",'&#39;');
}

// 初始图表仅用于预览。两个黄金样例共用模拟报价，各自独立管理交易。
const goldSample={title:'黄金',description:'Gold vs US Dollar',last:2648.50,ask:2648.68,delta:12.80,digits:2,unit:1,tickSize:.01,tickValue:1};
for(const info of [
  {symbol:'XAUUSD',...goldSample},
  {symbol:'XAUUSDc',...goldSample},
  {symbol:'BTCUSD',title:'比特币',description:'Bitcoin vs US Dollar',last:95910.20,ask:95928.20,delta:820,digits:2,unit:95,tickSize:.01,tickValue:.01},
  {symbol:'EURUSD',title:'欧元',description:'Euro vs US Dollar',last:1.08662,ask:1.08672,delta:-.00182,digits:5,unit:.00021,tickSize:.00001,tickValue:1},
  {symbol:'GBPUSD',title:'英镑',description:'Great Britain Pound vs US Dollar',last:1.27362,ask:1.27372,delta:.00325,digits:5,unit:.00032,tickSize:.00001,tickValue:1}
])addInstrument(info);

const samplePositions=[
  {id:701,symbol:'XAUUSD',side:1,lots:.10,open:2641.32,cents:7180},
  {id:702,symbol:'EURUSD',side:-1,lots:.20,open:1.08510,cents:-3240},
  {id:703,symbol:'BTCUSD',side:1,lots:.02,open:95100.20,cents:1620},
  {id:704,symbol:'XAUUSD',side:-1,lots:.05,open:2646.58,cents:-1050}
];
