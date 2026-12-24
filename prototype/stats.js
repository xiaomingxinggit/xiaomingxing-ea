// 只读取样例成交与独立的资金流水。时间戳用毫秒，金额用美分。
const statsDay=86400000,statsZone=8*3600000;
const statsMidnight=ms=>Math.floor((ms+statsZone)/statsDay)*statsDay-statsZone;
const statsTime=ms=>new Date(ms+statsZone).toISOString().slice(5,16).replace('T',' ');
let statsView='overview',statsRange='7',statsFlows=[];
function resetStats(){
  const now=Date.now(),today=statsMidnight(now);
  const before=(days,hour)=>today-days*statsDay+hour*3600000;
  statsFlows=[[20,10,-35000],[5,11,40000],[2,14,-25000]]
    .map(([d,h,cents])=>({ts:before(d,h),cents}));
  const prior=[6120,-2600,8200,4120,-5300,-2100,1300,3210,2310,-820,1000,4560];
  // 固定样本覆盖 30 天以前，确保“全部”能展示更早的成交。
  const archive=[
    [78,8400],[73,4230],[69,-3360],[64,7600],[58,-6810],[53,3200],[48,6040],[44,-2520],[40,7310],[37,-4020],[33,4620],[31,1730],
    [29,5560],[27,-2800],[25,-3260],[24,5380],[23,3770],[21,-5640],[19,4170],[17,1680],[15,4490],[14,-2150],[12,-1140],[10,3960],[9,-3320],[7,3960]
  ];
  const older=archive.map(([days,cents],i)=>({ts:before(days,i%2?16:10),cents}));
  const recent=[...prior,...samples].map((cents,i)=>{
    const j=i-prior.length;
    const ts=j<0?before(6-Math.floor(i/2),i%2?17:9):today+Math.floor((now-today)*(j+1)/(samples.length+1));
    return {ts,cents};
  });
  history=[...older,...recent].map(({ts,cents},i)=>{
    const row=samplePositions[i%samplePositions.length],m=markets[row.symbol];
    const close=m.last+(i%15-7)*m.unit;
    return {...row,id:500+i,ts,close,open:close-row.side*cents*m.tickSize/(100*row.lots*m.tickValue),cents};
  });
  statsView='overview';statsRange='7';
}
function statsAmount(id,value,signed=true){
  const el=$('#'+id);
  el.textContent=money(value,signed);
  el.className=signed?tone(value):'';
}
// 累计盈亏仅接收已平仓记录。单次批量平仓的同一时刻只画一个合计点。
function profitSeries(trades,start,end){
  const points=[{ts:start,value:0}];
  let total=0;
  for(const trade of trades){
    total+=trade.cents;
    if(points.length>1&&points.at(-1).ts===trade.ts)points.at(-1).value=total;
    else points.push({ts:trade.ts,value:total});
  }
  if(points.at(-1).ts<end)points.push({ts:end,value:total});
  return points;
}
function statsPlot(trades,start,end){
  const svg=$('#statsCurve'),cursor=$('#profitCursor');
  const points=profitSeries(trades,start,end),duration=Math.max(end-start,1);
  let high=0,low=0;
  for(const p of points){high=Math.max(high,p.value);low=Math.min(low,p.value)}
  const rough=Math.max(1,(high-low)/3.5),base=10**Math.floor(Math.log10(rough));
  const flat=high===low;
  const step=flat?50:Math.ceil(base*[1,1.5,2,2.5,3,4,5,6,8,10].find(n=>n*base>=rough));
  if(flat){high=100;low=-100}
  const min=Math.floor(low/step)*step,max=Math.ceil(high/step)*step;
  const y=v=>+(126-116*(v-min)/(max-min)).toFixed(2);
  const axis=n=>Math.abs(n)>=1000000?+(n/100000).toFixed(1)+'k':String(n/100);
  const left=Math.max(24,Math.max(axis(max).length,axis(min).length)*6+8),right=274;
  const x=ts=>+(left+(right-left)*(ts-start)/duration).toFixed(2);
  let grid='';
  for(let amount=min;amount<=max;amount+=step){
    grid+='<path d="M'+left+' '+y(amount)+'H'+right+'" stroke="var(--'+(amount?'line':'border')+')" stroke-dasharray="'+(amount?'3 3':'none')+'"/>'+
      '<text x="'+(left-6)+'" y="'+(y(amount)+3)+'" text-anchor="end">'+axis(amount)+'</text>';
  }
  const isDay=statsRange==='1'||duration<statsDay;
  const labels=[start];
  if(isDay){
    const stepSeconds=[1,5,10,15,30,60,120,300,600,900,1800,3600,7200,10800,14400,21600];
    const stride=1000*stepSeconds.find(n=>n*1000>=duration/(duration<240000?3:4.6));
    for(let time=start+stride;time<end-duration*.23;time+=stride)labels.push(time);
  }else{
    const ticks=Math.min(3,Math.floor(duration/statsDay));
    for(let i=1;i<ticks;i++)labels.push(start+Math.floor(duration*i/ticks));
  }
  if(duration>=1000)labels.push(end);
  labels.forEach((t,i)=>{
    const label=isDay?beijing(t).slice(0,duration<240000?8:5):statsTime(t).slice(0,5).replace('-','/');
    const anchor=i===0?'start':i===labels.length-1?'end':'middle';
    grid+='<text class="timeLabel" x="'+x(t)+'" y="146" text-anchor="'+anchor+'">'+label+'</text>';
  });
  const zero=y(0),last=points.at(-1);
  const line='M'+points.map(p=>x(p.ts)+' '+y(p.value)).join(' L');
  const shade=(id,color,edge)=>'<linearGradient id="'+id+'" gradientUnits="userSpaceOnUse" x1="0" x2="0" y1="'+edge+'" y2="'+zero+'">'+
    '<stop stop-color="var(--'+color+')" stop-opacity=".26"/><stop offset="1" stop-color="var(--'+color+')" stop-opacity=".015"/></linearGradient>';
  const split=(zero-10)/116;
  svg.setAttribute('aria-label','累计盈亏 '+money(last.value)+' USD，北京时间');
  svg.innerHTML='<defs>'+shade('profitFill','up',10)+shade('lossFill','down',126)+
    '<clipPath id="profits"><rect width="280" height="'+zero+'"/></clipPath>'+
    '<clipPath id="losses"><rect width="280" y="'+zero+'" height="152"/></clipPath>'+
    '<linearGradient id="lineColor" gradientUnits="userSpaceOnUse" x1="0" x2="0" y1="10" y2="126">'+
    '<stop offset="'+split+'" stop-color="var(--up)"/><stop offset="'+split+'" stop-color="var(--down)"/></linearGradient></defs>'+grid+
    '<path id="profitArea" d="'+line+' L'+x(last.ts)+' '+zero+' H'+left+'Z" fill="url(#profitFill)" clip-path="url(#profits)"/>'+
    '<path d="'+line+' L'+x(last.ts)+' '+zero+' H'+left+'Z" fill="url(#lossFill)" clip-path="url(#losses)"/>'+
    '<path id="profitLine" d="'+line+'" fill="none" stroke="'+(flat?'var(--muted)':'url(#lineColor)')+'" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/>'+
    '<circle cx="'+x(last.ts)+'" cy="'+y(last.value)+'" r="3.7" fill="var(--'+(tone(last.value)||'muted')+')" stroke="var(--surface)" stroke-width="1.5"/>'+
    '<g id="profitGuide" visibility="hidden"><path d="M0 6V128" stroke="var(--muted)" stroke-dasharray="3 3"/>'+
    '<circle r="3.6" fill="var(--surface)" stroke="var(--text)" stroke-width="1.6"/></g>';
  const guide=$('#profitGuide');
  let index=points.length-1;
  function inspect(i){
    index=Math.max(0,Math.min(i,points.length-1));
    const p=points[index],cx=x(p.ts);
    guide.setAttribute('transform','translate('+cx+',0)');
    guide.querySelector('circle').setAttribute('cy',y(p.value));
    guide.setAttribute('visibility','visible');
    cursor.hidden=false;
    cursor.textContent=statsTime(p.ts)+'　'+money(p.value)+' USD';
    cursor.style.left=cx>140?'0':'auto';
    cursor.style.right=cx>140?'auto':'0';
  }
  function hide(){cursor.hidden=true;guide.setAttribute('visibility','hidden')}
  hide();
  svg.onpointermove=svg.onpointerdown=e=>{
    const rect=svg.getBoundingClientRect(),pos=(e.clientX-rect.left)/rect.width*280;
    const ts=start+(pos-left)/(right-left)*duration;
    let i=0;
    while(i+1<points.length&&ts>=(points[i].ts+points[i+1].ts)/2)i++;
    inspect(i);
  };
  svg.onfocus=()=>inspect(index);
  svg.onkeydown=e=>{
    const keys={Home:0,End:points.length-1,ArrowLeft:index-1,ArrowRight:index+1};
    if(e.key==='Escape')hide();
    else if(Object.hasOwn(keys,e.key)){e.preventDefault();inspect(keys[e.key])}
  };
  svg.onblur=svg.onpointercancel=svg.onpointerleave=hide;
}
function renderStats(){
  const overview=statsView==='overview';
  $('#statsCaption').textContent=overview?'全账户累计盈亏':'全账户平仓明细';
  for(const btn of $$('[data-days]'))btn.setAttribute('aria-pressed',btn.dataset.days===statsRange);
  $('#statsOverview').hidden=offline||!overview;
  $('#statsList').hidden=offline||overview;
  $('#statsOffline').hidden=!offline;
  if(offline)return;
  const now=Date.now(),today=statsMidnight(now);
  const closed=history.filter(row=>row.ts<=now).sort((a,b)=>a.ts-b.ts);
  const start=statsRange==='all'?statsMidnight(closed[0]?.ts??now):today-(Number(statsRange)-1)*statsDay;
  const trades=closed.filter(row=>row.ts>=start);
  const pnl=sum(trades);
  if(overview){
    const counts=[trades.filter(r=>r.cents>0).length,trades.filter(r=>r.cents<0).length,trades.filter(r=>r.cents===0).length];
    const bars=$$('#scoreBar i');
    ['winCount','lossCount','evenCount'].forEach((id,i)=>{
      $('#'+id).textContent=counts[i];
      bars[i].hidden=!counts[i];
      bars[i].style.flex=counts[i];
    });
    $('#statsTotal').textContent='已平仓 '+trades.length+' 笔';
    statsAmount('realized',pnl);
    statsPlot(trades,start,now);

    // 当前账户值不受统计时段影响，资金流水仅参与余额、净值计算。
    const floating=sum(positions);
    const balance=1210900+sum(closed)+sum(statsFlows.filter(row=>row.ts<=now));
    statsAmount('floating',floating);
    statsAmount('balance',balance,false);
    statsAmount('equity',balance+floating,false);
    $('#balance').parentElement.hidden=$('#equity').parentElement.hidden=!prefs.details;
    return;
  }
  $('#closedCount').textContent='平仓 '+trades.length+' 笔';
  $('#closedPnl').className=tone(pnl);
  $('#closedPnl').textContent=money(pnl)+' USD';
  $('#statsRows').innerHTML=trades.reverse().map(row=>{
    const [date,time]=statsTime(row.ts).split(' ');
    return '<tr><td>'+date+'<small>'+time+'</small></td>'+
      '<td title="开仓 '+px(row.open,row.symbol)+' · 平仓 '+px(row.close,row.symbol)+'">'+htmlText(row.symbol)+'</td>'+
      '<td class="'+tone(row.side)+'">'+(row.side>0?'多':'空')+'</td><td>'+row.lots.toFixed(2)+'</td>'+
      '<td class="'+tone(row.cents)+'">'+money(row.cents)+'</td></tr>';
  }).join('')||'<tr><td class="empty" colspan="5">本期暂无记录</td></tr>';
}
for(const btn of $$('[data-stat],[data-days]'))btn.onclick=()=>{
  if(btn.dataset.stat)statsView=btn.dataset.stat;
  if(btn.dataset.days)statsRange=btn.dataset.days;
  $('#statsScroll').scrollTop=0;$('#statsPage').scrollTop=0;
  renderStats();
};
