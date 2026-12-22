'use strict';
// 指标偏好单独保存。null 表示自动取色，切主题不覆盖手动配色。
const indicatorKey='xmx-chart-indicators-1';
const lengths={ema:[9,21,34,55,89,144],ma:[5,10,20,60,120,250]};
function baseIndicators(){
  const averages=kind=>lengths[kind].map((length,i)=>({length,on:kind==='ema'&&i<2}));
  return {ema:averages('ema'),ma:averages('ma'),bb:{on:false}};
}
const indicators=baseIndicators();
let kind='ema';
const isLength=n=>Number.isInteger(n)&&n>=1&&n<=500;
// 按主题保存自选色，周期与开关在所有主题中共用。
const customColors={};
const overrides=()=>customColors[prefs.theme]??={ema:[],ma:[],bb:[]};
const isColor=c=>typeof c==='string'&&/^#[0-9a-f]{6}$/i.test(c);
try{
  const saved=JSON.parse(localStorage.getItem(indicatorKey));
  if(saved){
    for(const type of ['ema','ma'])indicators[type].forEach((line,i)=>{
      const row=saved[type]?.[i];
      if(row&&isLength(row.length)&&typeof row.on==='boolean'){
        line.on=row.on;line.length=row.length;
      }
    });
    indicators.bb.on=saved.bb?.on===true;
    // 旧版手选颜色只迁移给首次打开时使用的主题。
    for(const key of themeOrder){
      const savedPalette=saved.customColors?.[key]??(!saved.customColors&&key===prefs.theme?{
        ema:saved.ema?.map(r=>r.color),ma:saved.ma?.map(r=>r.color),bb:saved.bb?.colors
      }:null);
      if(!savedPalette)continue;
      customColors[key]={};
      for(const type of ['ema','ma','bb']){
        const row=savedPalette[type];
        customColors[key][type]=Array.isArray(row)?row.map(c=>isColor(c)?c:null):[];
      }
    }
  }
}catch{}

function movingAverage(values,n,exponential){
  let sum=0,previous=0;
  return values.map((value,i)=>{
    sum+=value-(i>=n?values[i-n]:0);
    if(i<n-1)return null;
    previous=exponential&&i>=n?previous+2/(n+1)*(value-previous):sum/n;
    return previous;
  });
}
function bollinger(values){
  const middle=movingAverage(values,20,false),upper=[],lower=[];
  middle.forEach((mean,i)=>{
    if(mean===null){upper.push(null);lower.push(null);return}
    let squared=0;
    for(let j=i-19;j<=i;j++)squared+=(values[j]-mean)**2;
    const delta=2*Math.sqrt(squared/20);
    upper.push(mean+delta);lower.push(mean-delta);
  });
  return {upper,middle,lower};
}
function indicatorPalette(){
  const style=getComputedStyle(document.documentElement),colors={};
  for(const type of ['ema','ma','bb']){
    const defaults=style.getPropertyValue('--'+type).trim().split(/\s+/);
    colors[type]=defaults.map((color,i)=>overrides()[type][i]||color);
  }
  return colors;
}
function indicatorLines(bars,count){
  const palette=indicatorPalette(),lines=[],values=bars.map(b=>b.close);
  for(const type of ['ema','ma']){
    indicators[type].forEach((r,i)=>{
      if(r.on)lines.push({values:movingAverage(values,r.length,type==='ema').slice(-count),color:palette[type][i],dash:type==='ma'?[6,3]:[],width:1.55});
    });
  }
  if(indicators.bb.on){
    const bands=bollinger(values.slice(-count-19));
    [bands.upper,bands.middle,bands.lower].forEach((line,i)=>{
      lines.push({values:line.slice(-count),color:palette.bb[i],dash:i===1?[2,3]:[],width:i===1?1.75:1.35});
    });
  }
  return lines;
}
function indicatorSummary(){
  const count=type=>type==='bb'?Number(indicators.bb.on):indicators[type].filter(r=>r.on).length;
  $('#indicatorMarket').textContent=symbol+' · '+period();
  for(const btn of $$('[data-kind]')){
    btn.setAttribute('aria-pressed',btn.dataset.kind===kind);
    btn.querySelector('output').textContent=count(btn.dataset.kind);
  }
  $('#indicatorTotal').textContent='已开 '+(count('ema')+count('ma'))+' 条均线'+(indicators.bb.on?' · 布林带':'');
  const palette=indicatorPalette()[kind];
  $$('.indLine').forEach((el,i)=>{
    const color=overrides()[kind][i];
    el.querySelector('input[type=color]').value=palette[i];
    const button=el.querySelector('button');
    button.disabled=!color;
    button.textContent=color?'自选':'自动';
  });
  $$('[data-pair]').forEach(btn=>{
    const start=Number(btn.dataset.pair);
    const both=indicators[kind].slice(start,start+2).every(line=>line.on);
    btn.textContent=both?'关闭本组':'开启本组';
  });
}
function updateIndicators(){
  try{localStorage.setItem(indicatorKey,JSON.stringify({...indicators,customColors}))}catch{}
  indicatorSummary();drawChart();
}
function renderIndicators(){
  const band=kind==='bb',rows=$('#indicatorRows');
  const colors=name=>'<input type="color" aria-label="'+name+' 颜色"><button title="恢复主题颜色" aria-label="'+name+' 恢复自动配色"></button>';
  $('#resetIndicators').textContent='重置'+(band?'布林带':' '+kind.toUpperCase());
  if(band){
    rows.innerHTML='<div id="bandsMeta"><div class="pair"><label class="line"><input id="bbEnabled" type="checkbox">显示布林带</label></div>'+
      '<p>周期 20　标准差 2　偏移 0</p></div>'+
      '<div class="indGroup">'+['上轨','中轨','下轨'].map((name,i)=>'<div class="indLine"><span>'+name+'</span><span class="muted">'+['+2σ','MA 20','−2σ'][i]+'</span>'+colors(name)+'</div>').join('')+'</div>';
    $('#bbEnabled').checked=indicators.bb.on;
    $('#bbEnabled').onchange=e=>{indicators.bb.on=e.target.checked;updateIndicators()};
  }else{
    const type=kind.toUpperCase();
    rows.innerHTML=[0,2,4].map(start=>{
      const group=indicators[kind].slice(start,start+2);
      const heading='<div class="pair"><span>第 '+(start/2+1)+' 组 <span class="badge">· 周期</span></span><button data-pair="'+start+'"></button></div>';
      return '<div class="indGroup">'+heading+group.map((r,i)=>{
        const name=type+' '+(start+i+1);
        return '<div class="indLine"><label class="line"><input type="checkbox" '+(r.on?'checked':'')+'>'+name+'</label>'+
          '<input type="number" aria-label="'+name+' 周期" value="'+r.length+'" min="1" max="500" step="1" required>'+colors(name)+'</div>';
      }).join('')+'</div>';
    }).join('');
    for(const btn of $$('[data-pair]'))btn.onclick=()=>{
      const start=Number(btn.dataset.pair),group=indicators[kind].slice(start,start+2);
      const enabled=!group.every(r=>r.on);
      group.forEach(r=>r.on=enabled);
      renderIndicators();updateIndicators();
    };
  }
  $$('.indLine').forEach((el,i)=>{
    const setColor=value=>{
      overrides()[kind][i]=value;
      updateIndicators();
    };
    el.querySelector('input[type=color]').oninput=e=>setColor(e.target.value);
    el.querySelector('button').onclick=()=>setColor(null);
    if(band)return;
    const line=indicators[kind][i],length=el.querySelector('input[type=number]');
    el.querySelector('input[type=checkbox]').onchange=e=>{line.on=e.target.checked;updateIndicators()};
    length.oninput=()=>{
      if(!isLength(length.valueAsNumber))return;
      line.length=length.valueAsNumber;updateIndicators();
    };
    length.onblur=()=>{
      if(!isLength(length.valueAsNumber)){length.value=line.length;notify('周期为 1 至 500 的整数，已恢复有效值')}
    };
  });
  indicatorSummary();
}
for(const btn of $$('[data-kind]'))btn.onclick=()=>{kind=btn.dataset.kind;renderIndicators()};
$('#resetIndicators').onclick=()=>{indicators[kind]=baseIndicators()[kind];overrides()[kind]=[];renderIndicators();updateIndicators()};
renderIndicators();
