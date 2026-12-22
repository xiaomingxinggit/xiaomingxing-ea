'use strict';
const $ = selector => document.querySelector(selector);
const $$ = selector => [...document.querySelectorAll(selector)];
const icons={
  palette:'<path d="M12 2a10 10 0 1 0 0 20c1.8 0 2.7-1.6 1.9-3.2-.9-1.9.1-3.3 2.1-3.3h1.5c2.8 0 4.5-2 4.5-4.6C22 6 17.5 2 12 2Z"/><g fill="currentColor" stroke="none"><circle cx="6.5" cy="13.3" r="1.4"/><circle cx="8.2" cy="8.2" r="1.4"/><circle cx="13.2" cy="6.6" r="1.4"/><circle cx="17.7" cy="9.5" r="1.4"/></g>',
  settings:'<path d="m10 2-.6 2.4-2.1 1.2-2.4-.5-2 3.5 1.6 1.8v3.2l-1.6 1.8 2 3.5 2.4-.5 2.1 1.2L10 22h4l.6-2.4 2.1-1.2 2.4.5 2-3.5-1.6-1.8v-3.2l1.6-1.8-2-3.5-2.4.5-2.1-1.2L14 2Z"/><circle cx="12" cy="12" r="3.4"/>',
  minus:'<path d="M5 12h14"/>',plus:'<path d="M5 12h14m-7-7v14"/>',
  reset:'<path d="M3 4v6h6M3.8 9a8.5 8.5 0 1 1 .4 7"/>'
};
const icon=key=>'<svg viewBox="0 0 24 24" class="icon" aria-hidden="true">'+icons[key]+'</svg>';
$('#preferences').innerHTML=icon('settings');
$('#cycleTheme').innerHTML=icon('palette');
$('#resetDemo').insertAdjacentHTML('afterbegin',icon('reset'));
const samples=[3820,-2150,6490,2860,-5870,9200,4520,0,-2900,4160,7500,5010];
const sum=rows=>rows.reduce((total,row)=>total+row.cents,0);
const lots=rows=>(rows.reduce((total,row)=>total+row.lots,0)).toFixed(2);
const tone=n=>n>0?'up':n<0?'down':'';
const format=(n,digits=2)=>n.toLocaleString('en-US',{minimumFractionDigits:digits,maximumFractionDigits:digits});
const px=(n,s=symbol)=>format(n,markets[s].digits);

const defaults={theme:'tv',reverse:false,large:false,details:true,showClock:true,volume:false,grid:true};
const themes={tv:'TV 红绿',light:'明亮白',classic:'经典黑'};
const themeOrder=Object.keys(themes);
const periods={
  M1:60,M2:120,M3:180,M4:240,M5:300,M6:360,M10:600,M12:720,M15:900,M20:1200,M30:1800,
  H1:3600,H2:7200,H3:10800,H4:14400,H6:21600,H8:28800,H12:43200,
  D1:86400,W1:604800,MN1:null
};
const commonPeriods=['M1','M5','M15','M30','H1','H4','D1'];
const storageKey='xmx-mt5-chart-preview-1';
let prefs={...defaults};
const chartPeriods=Object.create(null);
for(const key of Object.keys(markets))chartPeriods[key]='M15';
try{
  const saved=JSON.parse(localStorage.getItem(storageKey));
  if(saved){
    for(const key in defaults)if(typeof saved[key]===typeof defaults[key])prefs[key]=saved[key];
    if(!Object.hasOwn(themes,prefs.theme))prefs.theme=defaults.theme;
    if(Object.hasOwn(periods,saved.period)){
      for(const key of Object.keys(markets))chartPeriods[key]=saved.period;
    }
    for(const [key,value] of Object.entries(saved.periods??{})){
      if(typeof value==='string'&&Object.hasOwn(periods,value))chartPeriods[key]=value;
    }
  }
}catch{}
let nextTicket=801,positions=[],history=[],symbol=Object.keys(markets)[0],ask=true,offline=false;
const period=()=>chartPeriods[symbol];
let tab='market',section='stats',folded=false,selection=[],timer;
const panel=$('#ea'),chart=$('#chart');
function save(){try{localStorage.setItem(storageKey,JSON.stringify({...prefs,periods:chartPeriods}))}catch{}}
function notify(message){
  clearTimeout(timer);
  $('#message').textContent=message;
  $('#message').hidden=false;
  timer=setTimeout(()=>$('#message').hidden=true,2100);
}
function money(cents,signed=true){
  if(offline) return '—';
  return (cents>0 && signed?'+':'')+format(cents/100);
}
// 行情为固定种子的离线示例。均线与成交量从同一组 K 线计算。
const pad=n=>String(n).padStart(2,'0');
const beijing=ts=>new Date(ts+8*3600000).toISOString().slice(11,19);
let lastBar=0,lastDay=0,scale;
const sourceBars=new Map();
const planning=()=>section==='trade'&&tab==='plan'&&!!draft&&!offline&&$('#normal').hidden===false;
// 模拟服务器采用 UTC+0。周线从周日开始，月线按自然月推进。
function monthOpen(seconds,offset=0){
  const date=new Date(seconds*1000);
  return Date.UTC(date.getUTCFullYear(),date.getUTCMonth()+offset,1)/1000;
}
function barOpen(seconds,key){
  if(key==='MN1')return monthOpen(seconds);
  const anchor=key==='W1'?3*86400:0;
  return seconds-(seconds-anchor)%periods[key];
}
function tick(){
  const now=Date.now(),seconds=Math.floor(now/1000),key=period(),open=barOpen(seconds,key);
  const left=(key==='MN1'?monthOpen(open,1):open+periods[key])-seconds;
  if(lastDay!==statsMidnight(now)){
    lastDay=statsMidnight(now);
    renderStats();
  }
  const days=Math.floor(left/86400);
  const hms=[Math.floor(left/3600)%24,Math.floor(left/60)%60,left%60].map(pad).join(':');
  $('#now').textContent=beijing(now);
  $('#countdown').textContent=offline?'未连接':(days?days+'天 ':'')+hms;
  if(lastBar!==open){
    lastBar=open;
    drawChart();
  }
}
function series(count){
  let seed=(Object.keys(periods).indexOf(period())+2)*191+Object.keys(markets).indexOf(symbol)*83;
  function rand(){seed=(seed*16807)%2147483647;return seed/2147483647}
  const m=markets[symbol],scale=m.unit*((periods[period()]??30*86400)/900)**.27*(m.delta>0?1:-1);
  const profile=[0,2.8,1.2,4.8,5,8.1,6.9,4.5,5.7,2.8,3.7,3,7.2,9.3,8.3,11.6,14.1,12.7,13.8,10,10.2,7.7,9.7,8.6,12.7,13.5,16.6,15.1,17.7,15,15.6,12.6,13.7];
  const data=[];
  let close=m.last-(profile.at(-1)+1)*scale;
  for(let i=-520;i<count;i++){
    const progress=Math.max(0,i)/(count-1)*(profile.length-1);
    const j=Math.floor(progress),w=progress-j;
    let target=profile[j]*(1-w)+(profile[j+1]??profile[j])*w;
    if(i<0)target=Math.sin(i*.08)*2+Math.sin(i*.023)*4;
    const open=close;
    const noise=(rand()-.5)*1.95+Math.sin(i*1.12)*.33;
    close=i===count-1?m.last:m.last+(target-profile.at(-1)+noise)*scale;
    const spread=Math.abs(scale);
    const high=Math.max(open,close)+(.13+rand()**1.6*1.2)*spread;
    const low=Math.min(open,close)-(.15+rand()**1.7*1.25)*spread;
    const volume=5+rand()**2*21+Math.abs(open-close)/spread*(5+rand()*9);
    data.push({open,close,high,low,volume});
  }
  return data;
}
const canvas=$('#priceChart');
function drawChart(){
  const W=canvas.clientWidth,H=canvas.clientHeight;
  if(W<80||H<100)return;
  const ratio=window.devicePixelRatio||1,ctx=canvas.getContext('2d');
  canvas.width=Math.round(W*ratio);canvas.height=Math.round(H*ratio);ctx.scale(ratio,ratio);
  const style=getComputedStyle(document.documentElement);
  const color=name=>style.getPropertyValue('--'+name).trim();
  const mobile=W<=660,axis=color('axis'),grid=color('grid'),right=W-(mobile?56:62),bottom=H-21;
  const gap=mobile?6:Math.max(8,Math.ceil(right*.89/160)),span=planning()&&!mobile?Math.max(110,right-$('#drawing').offsetWidth-32):right*.89,count=Math.max(2,Math.floor(span/gap));
  // 只裁切视窗。切换页签或缩放窗口不重新生成同一品种、周期的行情。
  const cacheKey=symbol+'|'+period();
  if(!sourceBars.has(cacheKey))sourceBars.set(cacheKey,series(160));
  const allBars=sourceBars.get(cacheKey),data=allBars.slice(-count);
  const x=i=>i*gap+3.5;
  const compact=mobile&&planning()&&!folded;
  const drawingBottom=compact?H-panel.offsetHeight-50:bottom-18;
  const top=compact?Math.max(25,Math.min(85,drawingBottom-80)):Math.min(113,H*.16);
  const height=compact?Math.max(55,drawingBottom-top):H*(prefs.volume ? .72 : .77);
  const overlays=indicatorLines(allBars,count);
  const bounds=overlays.flatMap(line=>line.values);
  if(planning())bounds.push(...planBounds());
  const floor=Math.min(...data.map(b=>b.low),...bounds),ceil=Math.max(...data.map(b=>b.high),...bounds);
  const y=price=>top+(ceil-price)/(ceil-floor)*height;
  scale={y,step:(ceil-floor)/height,right,bottom:drawingBottom};
  function line(x1,y1,x2,y2,c,dash=[]){
    ctx.strokeStyle=c;ctx.lineWidth=1;ctx.setLineDash(dash);ctx.beginPath();
    ctx.moveTo(x1,y1);ctx.lineTo(x2,y2);ctx.stroke();ctx.setLineDash([]);
  }
  function text(value,left,at,c,align='left'){
    ctx.fillStyle=c;ctx.textAlign=align;ctx.textBaseline='middle';
    ctx.font=(mobile?10:11)+'px Tahoma, sans-serif';ctx.fillText(value,left,at);
  }
  const raw=(ceil-floor)/Math.max(3,Math.round(height/48));
  const base=10**Math.floor(Math.log10(raw));
  const inc=base*[1,1.25,1.5,2,2.5,3,4,5,6,8,10].find(v=>v>=raw/base);
  const last=data.at(-1),py=y(last.close);
  for(let p=Math.ceil(floor/inc)*inc-6*inc;p<=ceil+inc*5;p+=inc){
    const at=Math.floor(y(p))+.5;
    if(at<7||at>bottom-7)continue;
    if(prefs.grid)line(0,at,right,at,grid,[2,3]);
    line(right,at,right+3,at,axis);
    if(Math.abs(at-py)>14)text(p.toFixed(markets[symbol].digits),right+6,at,axis);
  }
  const size=periods[period()];
  const stamp=i=>size===null?monthOpen(lastBar,i-count+1)*1000:(lastBar+(i-count+1)*size)*1000;
  const spacing=mobile?16:13;
  const months='Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split(' ');
  for(let i=1;i*gap<right+1;i+=spacing){
    const left=x(i),ts=stamp(i),date=new Date(ts);
    if(prefs.grid)line(left,0,left,bottom,grid,[2,3]);
    line(left,bottom,left,bottom+3,axis);
    const dateText=date.getUTCDate()+' '+months[date.getUTCMonth()];
    const label=size===null?months[date.getUTCMonth()]+' '+date.getUTCFullYear():i===1||size>=86400?dateText+' '+date.getUTCFullYear():dateText+' '+date.toISOString().slice(11,16);
    if(left<right-36)text(label,i===1?2:left,bottom+11,axis,i===1?'left':'center');
  }
  line(right+.5,0,right+.5,bottom,axis);line(0,bottom+.5,right,bottom+.5,axis);
  const maxV=prefs.volume?Math.max(...data.map(b=>b.volume)):0;
  ctx.setLineDash([]);
  data.forEach((b,i)=>{
    const center=x(i),long=b.close>=b.open,c=color(long?'buy':'sell');
    const low=Math.max(1,Math.round(Math.abs(y(b.close)-y(b.open))));
    line(center,y(b.high),center,y(b.low),c);
    ctx.fillStyle=c;
    const bodyTop=Math.round(Math.min(y(b.open),y(b.close)));
    ctx.fillRect(center-2.5,bodyTop,5,low);
    if(prefs.theme==='classic'&&long&&low>3){
      ctx.fillStyle=color('chart');ctx.fillRect(center-1.5,bodyTop+1,3,low-2);
    }
    if(maxV){
      ctx.fillStyle=c;ctx.globalAlpha=.6;
      const h=b.volume/maxV*H*.095;
      ctx.fillRect(center-.5,bottom-h-1,1,h);ctx.globalAlpha=1;
    }
  });
  for(const line of overlays){
    ctx.lineJoin='round';ctx.strokeStyle=line.color;ctx.lineWidth=line.width;
    ctx.setLineDash(line.dash);ctx.beginPath();
    line.values.forEach((value,i)=>i?ctx.lineTo(x(i),y(value)):ctx.moveTo(x(i),y(value)));
    ctx.stroke();
  }
  ctx.setLineDash([]);
  const f=n=>n.toFixed(markets[symbol].digits);
  if(!offline){
    line(0,Math.round(py)+.5,right,Math.round(py)+.5,color('muted'));
    ctx.fillStyle=color('axis');ctx.fillRect(right,py-7,W-right,15);
    text(f(last.close),right+5,py+1,color('chart'));
  }
  positionDrawing();
  $('#ohlc').textContent=offline?'': [last.open,last.high,last.low,last.close].map(f).join('  ');
}
function renderChart(){
  const m=markets[symbol];
  const name=m.description||m.title||'模拟行情';
  $('#symbolLabel').textContent=symbol+','+period()+': '+name;
  const quote=n=>{
    const text=n.toFixed(m.digits);
    return offline?'—':text.slice(0,-2)+'<b>'+text.slice(-2)+'</b>';
  };
  $('#bid').innerHTML=quote(m.last);$('#offer').innerHTML=quote(m.ask);
  $('#clock').hidden=!prefs.showClock;
  tick();drawChart();
}
