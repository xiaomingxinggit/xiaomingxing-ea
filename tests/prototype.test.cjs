// 离线原型回归测试。已安装 Playwright 与 Chromium 时，运行 node --test tests/prototype.test.cjs。
const {test,before,after}=require('node:test');
const assert=require('node:assert/strict');
const {resolve}=require('node:path');
const {pathToFileURL}=require('node:url');
const {chromium}=require('playwright');

let browser;
before(async()=>{
  browser=await chromium.launch({executablePath:process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH});
});
after(async()=>{await browser?.close()});

async function preview(t){
  const page=await browser.newPage({offline:true,viewport:{width:1180,height:740}});
  page.setDefaultTimeout(3500);
  const failures=[];
  page.on('pageerror',e=>failures.push(e.message));
  page.on('request',r=>{if(!r.url().startsWith('file:'))failures.push(r.url())});
  t.after(async()=>{await page.close();assert.deepEqual(failures,[])});
  await page.goto(pathToFileURL(resolve(__dirname,'../prototype/index.html')).href);
  return page;
}

test('主导航、辅助页和弹窗保持外框尺寸，拖动后切页不改变位置',async t=>{
  const page=await preview(t);
  const panel=page.locator('#ea'),nav=page.locator('.tabs');
  assert.deepEqual(await nav.locator('button').allTextContents(),['统计','交易','指标','快捷平仓']);
  for(const [width,height] of [[1180,740],[850,550],[375,700]]){
    await page.setViewportSize({width,height});
    for(const large of [false,true]){
      await page.click('#preferences');
      await page.locator('#large').setChecked(large);
      await page.click('#settings .back');
      const box=await panel.boundingBox(),top=await nav.boundingBox();
      assert(box.x>=0&&box.y>=0&&box.x+box.width<=width&&box.y+box.height<=height);
      for(const id of ['tradeTab','marketTab','limitTab','planTab','holdingTab','ordersTab','indicatorsTab','quickTab','closeAll','cancelClose','statsTab']){
        await page.click('#'+id);
        assert.deepEqual(await panel.boundingBox(),box,id);
        if(id!=='closeAll')assert.deepEqual(await nav.boundingBox(),top,id);
      }
    }
  }
  await page.setViewportSize({width:1300,height:920});
  // resize 事件负责重绘和面板定位，避免读取到窄屏时的标题栏坐标。
  await page.waitForFunction(()=>{
    const canvas=document.querySelector('#priceChart');
    return canvas.width===Math.round(1300*devicePixelRatio);
  });
  const grip=await page.locator('#grip').boundingBox();
  await page.mouse.move(grip.x+50,grip.y+15);
  await page.mouse.down();await page.mouse.move(405,181,{steps:4});await page.mouse.up();
  const moved=await panel.boundingBox();
  assert(moved.x>250);
  for(const id of ['tradeTab','quickTab','statsTab']){
    await page.click('#'+id);
    assert.deepEqual(await panel.boundingBox(),moved);
  }
});

test('北京时间在统计概览和明细内持续更新，右上角仅控制收盘倒计时',async t=>{
  const page=await preview(t);
  await page.clock.setFixedTime(new Date('2026-12-24T15:59:59Z'));
  await page.reload();
  assert.equal(await page.locator('#statsPage #now').count(),1);
  assert.equal(await page.innerText('#now'),'23:59:59');
  assert.match(await page.innerText('#statsPage'),/北京时间\s*23:59:59/);
  assert.doesNotMatch(await page.innerText('#clock'),/北京时间/);
  assert.equal(await page.innerText('#countdown'),'00:00:01');
  const box=await page.locator('#ea').boundingBox();
  await page.click('[data-stat=closed]');
  assert(await page.isVisible('#now'));
  await page.click('#tradeTab');
  assert(await page.isHidden('#now'));
  assert(await page.isVisible('#countdown'));
  await page.click('#preferences');await page.uncheck('#showClock');
  await page.check('#offline');await page.click('#settings .back');
  await page.click('#statsTab');
  assert(await page.isVisible('#now'));
  assert(await page.isHidden('#clock'));
  await page.clock.setFixedTime(new Date('2026-12-24T16:00:00Z'));
  await page.waitForFunction(()=>document.querySelector('#now').textContent==='00:00:00');
  assert.deepEqual(await page.locator('#ea').boundingBox(),box);
});

test('累计盈亏按成交时间归集，四档筛选不影响当前账户数据',async t=>{
  const page=await preview(t);
  await page.clock.setFixedTime(new Date('2026-12-22T06:20:00Z'));
  await page.reload();
  assert.doesNotMatch(await page.innerText('#statsPage'),/出金|入金|期初|期末|资金流水|USDC/);
  assert.equal(await page.locator('[data-stat=cash]').count(),0);
  for(const [range,total,count] of [['1','+326.40',12],['7','+526.40',24],['30','+673.00',38],['all','+937.20',50]]){
    await page.click('[data-days="'+range+'"]');
    assert.equal(await page.innerText('#realized'),total);
    assert.equal(await page.innerText('#balance'),'12,846.20');
    assert.equal(await page.innerText('#equity'),'12,891.30');
    assert.equal(await page.innerText('#floating'),'+45.10');
    assert.match(await page.innerText('#statsPage'),/USD/);
    const chart=page.locator('#statsCurve');
    assert.match(await chart.getAttribute('aria-label'),/累计盈亏/);
    const times=await chart.locator('.timeLabel').allTextContents();
    assert(times.length>=2);
    if(range==='1'){assert.equal(times[0],'00:00');assert.equal(times.at(-1),'14:20')}
    else assert.match(times[0],/\d+\/\d+/);
    await chart.focus();
    await page.keyboard.press('Home');
    assert.match(await page.innerText('#profitCursor'),/0\.00/);
    await page.keyboard.press('End');
    assert((await page.innerText('#profitCursor')).includes(total));
    await page.click('[data-stat=closed]');
    assert.equal(await page.locator('#statsRows tr').count(),count);
    await page.click('[data-stat=overview]');
  }
  const path=()=>page.locator('#profitLine').getAttribute('d');
  const base=await path();
  await page.evaluate(()=>{
    statsFlows.push({ts:Date.now()-2000,cents:950000},{ts:Date.now()-1000,cents:-510000});
    renderStats();
  });
  assert.equal(await path(),base);
  assert.equal(await page.innerText('#balance'),'17,246.20');
  await page.click('#preferences');await page.uncheck('#details');await page.click('#settings .back');
  assert(await page.isVisible('#statsCurve'));assert(await page.isHidden('#balance'));
});

test('无成交、亏损、同一时间平仓和跨北京日界的曲线保持有效',async t=>{
  const page=await preview(t);
  await page.click('[data-days="1"]');
  await page.evaluate(()=>{
    const start=statsMidnight(Date.now());
    history=[{ts:start-1,cents:2222},{ts:start,cents:-200},{ts:start,cents:50}];
    renderStats();
  });
  assert.equal(await page.innerText('#realized'),'-1.50');
  await page.evaluate(()=>{history=[];renderStats()});
  assert.equal(await page.innerText('#realized'),'0.00');
  assert.doesNotMatch(await page.locator('#profitLine').getAttribute('d'),/NaN|Infinity/);
});

test('成交量默认关闭，启用后图表更新并记住设置',async t=>{
  const page=await preview(t);
  await page.clock.setFixedTime(new Date('2026-12-22T03:10:00Z'));
  await page.reload();
  const snapshot=()=>page.locator('#priceChart').evaluate(c=>c.toDataURL());
  await page.click('#preferences');
  assert(!await page.isChecked('#volume'));
  const original=await snapshot();
  await page.check('#volume');
  assert((await snapshot())!==original);
  await page.reload();await page.click('#preferences');
  assert(await page.isChecked('#volume'));
  await page.uncheck('#volume');
  assert((await snapshot())===original);
});

const chartWindow=(page,key)=>page.click('#chartWindows [data-chart="'+key+'"]');

test('仅保留三个主题，已下线的偏好安全回退，其余设置保留',async t=>{
  const page=await preview(t);
  const names=await page.locator('[data-palette]').allTextContents();
  assert.deepEqual(names,['TV 红绿','明亮白','经典黑']);
  await page.evaluate(()=>localStorage.setItem(storageKey,JSON.stringify({theme:'retired',grid:false,period:'H4'})));
  await page.reload();
  for(const expected of ['tv','light','classic','tv']){
    assert.equal(await page.getAttribute('html','data-theme'),expected);
    await page.click('#cycleTheme');
  }
  await page.reload();
  assert.equal(await page.getAttribute('html','data-theme'),'light');
  assert.match(await page.innerText('#symbolLabel'),/^XAUUSD,H4/);
  await page.click('#preferences');
  assert(!await page.isChecked('#grid'));
});

test('周期栏切换主图、倒计时和指标，各窗口独立记住周期',async t=>{
  const page=await preview(t);
  await page.clock.setFixedTime(new Date('2026-12-22T06:14:05Z'));await page.reload();
  assert.deepEqual(await page.locator('#ea [data-period]').allTextContents(),['M1','M5','M15','M30','H1','H4','D1']);
  assert.equal(await page.locator('#period option').count(),21);
  const stats=await page.innerText('#realized'),first=await page.innerText('#ohlc');
  await page.click('[data-period="H1"]');
  assert.equal(await page.innerText('#countdown'),'00:45:55');
  assert.notEqual(await page.innerText('#ohlc'),first);
  assert.match(await page.innerText('#symbolLabel'),/^XAUUSD,H1/);
  assert.equal(await page.innerText('#realized'),stats);
  await page.click('#indicatorsTab');
  assert.match(await page.innerText('#indicatorMarket'),/XAUUSD · H1/);
  await chartWindow(page,'BTCUSD');
  assert.match(await page.innerText('#indicatorMarket'),/BTCUSD · M15/);
  await page.selectOption('#period','M12');
  assert.equal(await page.innerText('#countdown'),'00:09:55');
  await chartWindow(page,'XAUUSD');
  assert.equal(await page.inputValue('#period'),'H1');
  await page.reload();
  assert.equal(await page.inputValue('#period'),'H1');
  await chartWindow(page,'BTCUSD');
  assert.equal(await page.inputValue('#period'),'M12');
  await page.selectOption('#period','W1');
  assert.equal(await page.innerText('#countdown'),'4天 17:45:55');
  await page.clock.setFixedTime(new Date('2024-02-28T22:50:33Z'));
  await page.selectOption('#period','MN1');
  assert.equal(await page.innerText('#countdown'),'1天 01:09:27');
});

test('交易助手无跨品种入口，持仓、浮盈亏、逐笔平仓和快捷平仓跟随图表',async t=>{
  const page=await preview(t);
  assert.equal(await page.locator('#ea #market,#ea select#chartSymbol,#ea [data-chart]').count(),0);
  await page.click('#tradeTab');await page.click('#holdingTab');
  assert.match(await page.innerText('#chartSymbol'),/XAUUSD/);
  assert.equal(await page.innerText('#holdingCount'),'2');
  assert.equal(await page.innerText('#totalPnl'),'+61.30 USD');
  assert.doesNotMatch(await page.innerText('#positionsBody'),/BTCUSD|EURUSD/);
  await page.click('#collapse');assert.equal(await page.innerText('#compactValue'),'+61.30');await page.click('#collapse');
  await page.click('#positionsBody .single');
  assert.match(await page.innerText('#confirmDetails'),/XAUUSD/);
  await chartWindow(page,'BTCUSD');
  assert(await page.isHidden('#confirmation'));
  assert.equal(await page.innerText('#holdingCount'),'1');
  assert.equal(await page.innerText('#totalPnl'),'+16.20 USD');
  await page.click('#positionsBody .single');await page.click('#confirmClose');
  assert.equal(await page.innerText('#holdingCount'),'0');
  await page.click('#quickTab');assert(await page.isDisabled('#closeAll'));
  await chartWindow(page,'XAUUSD');assert.equal(await page.innerText('#targetInfo'),'2 笔 · 0.15 手');
  await page.click('#closeAll');await chartWindow(page,'EURUSD');
  assert(await page.isHidden('#confirmation'));
  assert.equal(await page.innerText('#scopePnl'),'-32.40');
  await page.click('#preferences');await page.click('#defaults');await page.click('#settings .back');
  assert.match(await page.innerText('#chartSymbol'),/EURUSD/);
  await page.click('#statsTab');
  assert.equal(await page.innerText('#floating'),'+28.90');
  assert.equal(await page.innerText('#realized'),'+542.60');
});

test('图表隔离市价、限价、画线草稿和撤单，切换周期不丢失草稿',async t=>{
  const page=await preview(t);
  await page.click('#tradeTab');
  await page.fill('#marketVolume','0.50');await page.uncheck('#marketAsk');
  await page.click('#limitTab');await page.fill('#limitEntry','2645.50');await page.click('#submitLimit');
  await page.click('#planTab');await page.fill('#tp','2655.50');
  await page.click('[data-period=H4]');
  assert.equal(await page.inputValue('#tp'),'2655.50');
  await chartWindow(page,'BTCUSD');
  assert.equal(await page.innerText('#ordersCount'),'0');
  assert.notEqual(await page.inputValue('#tp'),'2655.50');
  await page.click('#marketTab');
  assert.equal(await page.inputValue('#marketVolume'),'0.10');
  assert(await page.isChecked('#marketAsk'));
  await page.click('#planTab');await page.click('#placeLimit');await page.click('#ordersTab');
  assert.match(await page.innerText('#pendingList'),/BTCUSD/);
  assert.doesNotMatch(await page.innerText('#pendingList'),/XAUUSD/);
  await page.click('[data-cancel]');
  assert.equal(await page.innerText('#ordersCount'),'0');
  await chartWindow(page,'XAUUSD');
  assert.equal(await page.innerText('#ordersCount'),'1');
  assert.match(await page.innerText('#pendingList'),/2645\.50/);
  await page.click('#planTab');assert.equal(await page.inputValue('#tp'),'2655.50');
  await page.click('#limitTab');assert.equal(await page.inputValue('#limitEntry'),'2645.50');
  await page.click('#marketTab');assert.equal(await page.inputValue('#marketVolume'),'0.50');
  await page.click('#quickTab');await page.uncheck('#ask');
  await chartWindow(page,'GBPUSD');
  assert(await page.isChecked('#ask'));assert(await page.isDisabled('#closeAll'));
  await chartWindow(page,'XAUUSD');
  assert(!await page.isChecked('#ask'));
  await page.click('[data-action=long]');
  assert.equal(await page.innerText('#targetInfo'),'1 笔 · 0.05 手');
  await chartWindow(page,'EURUSD');
  assert.equal(await page.innerText('#scopePnl'),'-32.40');
});

async function openChart(page,code,fields={},withPositions=true){
  await page.click('#newChart');
  await page.fill('#newSymbol',code);
  if(Object.keys(fields).length){
    await page.locator('#chartDialog details').evaluate(e=>e.open=true);
    for(const [id,value] of Object.entries(fields))await page.fill('#'+id,String(value));
  }
  await page.locator('#seedPositions').setChecked(withPositions);
  await page.click('#openChart');
}

test('XAUUSDc 市价单默认 1 手，完整代码匹配并独立保留手数草稿',async t=>{
  const page=await preview(t);
  await page.click('#tradeTab');
  const volume=()=>page.inputValue('#marketVolume');
  assert.equal(await volume(),'0.10');
  await openChart(page,'xauusdc',{},false);
  assert.equal(await volume(),'1.00');
  await page.fill('#marketVolume','2.35');
  await openChart(page,'XAUUSDc.raw',{},false);
  assert.equal(await volume(),'0.10');
  await chartWindow(page,'XAUUSDc');
  assert.equal(await volume(),'1.00');
  await page.click('#buyMarket');
  assert.match(await page.innerText('#orderDetails'),/手数\s*1\.00/);
  await page.click('#cancelMarket');
  await chartWindow(page,'xauusdc');
  assert.equal(await volume(),'2.35');
  await page.click('#preferences');await page.click('#resetDemo');
  assert.equal(await volume(),'1.00');
  await chartWindow(page,'XAUUSD');assert.equal(await volume(),'0.10');
  await chartWindow(page,'BTCUSD');assert.equal(await volume(),'0.10');
});

test('市价快捷手数五档同排，点击只填入手数并跟随输入和加减按钮高亮',async t=>{
  const page=await preview(t);
  await page.click('#tradeTab');
  const shortcuts=page.locator('.marketLots button');
  const selected=()=>page.locator('.marketLots [aria-pressed=true]').allTextContents();
  const values=['0.25','0.5','1','3','5'];
  assert.deepEqual(await shortcuts.allTextContents(),values);
  await chartWindow(page,'XAUUSDc');
  assert.deepEqual(await selected(),['1']);
  const initial=await page.innerText('#holdingCount');
  for(const [i,value] of values.entries()){
    await shortcuts.nth(i).click();
    assert.equal(await page.inputValue('#marketVolume'),Number(value).toFixed(2));
    assert.deepEqual(await selected(),[value]);
    assert(await page.isHidden('#marketCheck'));
    assert.equal(await page.innerText('#holdingCount'),initial);
  }
  await page.click('#moreLots');
  assert.equal(await page.inputValue('#marketVolume'),'5.01');
  assert.deepEqual(await selected(),[]);
  await page.click('#lessLots');
  assert.deepEqual(await selected(),['5']);
  await page.fill('#marketVolume','0.50');
  assert.deepEqual(await selected(),['0.5']);
  await page.click('#preferences');await page.check('#large');await page.click('#settings .back');
  await page.setViewportSize({width:320,height:650});
  const boxes=await shortcuts.evaluateAll(buttons=>buttons.map(b=>[b.offsetTop,b.scrollWidth<=b.clientWidth]));
  assert(boxes.every(([top,fits])=>top===boxes[0][0]&&fits));
  await page.click('#sellMarket');
  assert.match(await page.innerText('#orderDetails'),/手数\s*0\.50/);
});

test('加入 XAUUSDc 的初始图表标签在小窗口完整显示',async t=>{
  const page=await preview(t);
  for(const width of [320,375,390,420,531,590,660,720,1180]){
    await page.setViewportSize({width,height:680});
    const strip=page.locator('#chartStrip');
    assert(await strip.evaluate(el=>el.scrollWidth<=el.clientWidth),width+'px 图表栏');
    assert(await strip.locator('.code').evaluateAll(codes=>codes.every(el=>el.scrollWidth<=el.clientWidth)),width+'px 品种代码');
  }
});

test('运行时新增任意图表，按完整代码区分同名后缀，切换会清掉原图待确认操作',async t=>{
  const page=await preview(t);
  await page.click('#tradeTab');await page.click('#buyMarket');
  await openChart(page,'XAUUSD.pro');
  assert(await page.isHidden('#marketCheck'));
  assert.equal(await page.textContent('#orderDetails'),'');
  assert.match(await page.innerText('#chartSymbol'),/^XAUUSD\.pro/);
  assert.match(await page.innerText('#symbolLabel'),/^XAUUSD\.pro,M15/);
  assert.equal(await page.innerText('#holdingCount'),'3');
  assert.equal(await page.locator('#ea #newChart,#ea #chartDialog').count(),0);
  await page.click('#limitTab');await page.click('#submitLimit');await page.click('[data-period="H4"]');
  await page.click('#quickTab');await page.click('#closeAll');
  await openChart(page,'XAUUSD.pro2',{},false);
  assert.equal(await page.textContent('#confirmDetails'),'');
  assert.equal(await page.innerText('#ordersCount'),'0');
  assert.equal(await page.innerText('#holdingCount'),'0');
  assert(await page.isDisabled('#closeAll'));
  await page.click('#tradeTab');await page.click('#marketTab');
  await page.click('#sellMarket');await page.click('#confirmMarket');
  assert.equal(await page.innerText('#holdingCount'),'1');
  await chartWindow(page,'XAUUSD.pro');
  assert.equal(await page.innerText('#ordersCount'),'1');
  assert.equal(await page.inputValue('#period'),'H4');
  await page.click('#quickTab');await page.click('#closeAll');await page.click('#confirmClose');
  assert.equal(await page.innerText('#holdingCount'),'0');
  await chartWindow(page,'XAUUSD.pro2');assert.equal(await page.innerText('#holdingCount'),'1');
  await chartWindow(page,'XAUUSD');assert.equal(await page.innerText('#holdingCount'),'2');
  assert.equal(await page.inputValue('#period'),'M15');
});

test('交易各页可一键按每笔 USD 推保本，保留止盈、挂单、其他品种与更优止损',async t=>{
  const page=await preview(t);
  await page.click('#tradeTab');
  for(const tab of ['market','limit','plan','orders','holding']){
    await page.click('#'+tab+'Tab');
    assert(await page.isVisible('#beApply'));
    assert.equal(await page.inputValue('#beAmount'),'1.00');
  }
  await page.click('#limitTab');await page.click('#submitLimit');
  await page.click('#holdingTab');
  await page.evaluate(()=>{
    positions.push(
      {symbol,side:-1,id:765,lots:.20,open:2650,cents:2640,sl:2652,tp:2645},
      {symbol,side:1,id:766,lots:.03,open:2640,cents:2550,sl:2642,tp:2650},
      {symbol:symbol+'.m',side:1,id:767,lots:.05,open:2641,cents:3750}
    );
    renderAccount();
  });
  const snapshot=()=>page.evaluate(()=>({pending,history,positions}));
  const before=await snapshot();
  assert.match(await page.innerText('#beSummary'),/可推 2 笔/);
  await page.click('#beApply');
  const after=await snapshot();
  const expected=before.positions.map(row=>{
    if(row.id===701)return {...row,sl:2641.42};
    if(row.id===765)return {...row,sl:2649.95};
    return row;
  });
  assert.deepEqual(after,{...before,positions:expected});
  assert.match(await page.innerText('#beSummary'),/已推 2 笔/);
  assert.match(await page.innerText('#positionsBody'),/止损 2,641\.42/);
  assert(await page.isDisabled('#beApply'));
  await page.fill('#beAmount','0.50');assert(await page.isDisabled('#beApply'));
  await page.fill('#beAmount','2.05');await page.click('#beApply');
  const updated=await snapshot();
  assert.equal(updated.positions.find(r=>r.id===701).sl,2641.53);
  assert.equal(updated.positions.find(r=>r.id===765).sl,2649.89);
  await page.click('#preferences');await page.click('#resetDemo');
  assert.equal(await page.evaluate(()=>scoped()[0].sl),undefined);
});

test('推保本金额跟随品种保存，允许零，空值、负值、超精度、断线和无仓均禁用',async t=>{
  const page=await preview(t);
  await page.click('#tradeTab');
  for(const value of ['','-1','1.001','1e25']){
    await page.fill('#beAmount',value);
    assert(await page.isDisabled('#beApply'),value);
    assert.match(await page.innerText('#beSummary'),/金额/);
  }
  await page.fill('#beAmount','2.37');
  await chartWindow(page,'GBPUSD');assert(await page.isDisabled('#beApply'));
  await chartWindow(page,'BTCUSD');assert.equal(await page.inputValue('#beAmount'),'1.00');
  await page.fill('#beAmount','0');await page.click('#beApply');
  assert.equal(await page.evaluate(()=>scoped()[0].sl),95100.20);
  await page.reload();await page.click('#tradeTab');
  assert.equal(await page.inputValue('#beAmount'),'2.37');
  await page.click('#preferences');await page.check('#offline');await page.click('#settings .back');
  assert(await page.isDisabled('#beApply'));assert.match(await page.innerText('#beSummary'),/断线|未连接/);
});

test('按各自最小跳动、每手跳值与实际手数对齐止损，含空单 Ask、最小距离及冻结限制',async t=>{
  const page=await preview(t);
  await openChart(page,'指数_A#26',{newBid:'100.00',newAsk:'100.50',newTick:'0.25',newValue:'1.25',newStops:50,newFreeze:25},false);
  await page.click('#tradeTab');await page.click('#holdingTab');
  await page.evaluate(()=>{
    const add=(id,side,lots,open,extra={})=>positions.push({id,symbol,side,lots,open,cents:1000,...extra});
    add(100,1,.30,96);
    add(101,-1,.50,104);
    add(102,-1,.50,101.25);
    add(103,1,.50,99.25);
    add(104,1,.50,99);
    add(105,-1,.50,104,{tp:100.75});
    add(106,-1,.50,104,{sl:102});
    renderAccount();
  });
  await page.click('#beApply');
  assert.deepEqual(await page.evaluate(()=>scoped().map(r=>r.sl??null)),[96.75,103.5,null,null,99.5,null,102]);
  assert.match(await page.innerText('#beSummary'),/已推 3 笔/);
  assert(await page.isDisabled('#beApply'));
  await page.click('#marketTab');await page.fill('#marketSL','87');
  assert(await page.isDisabled('#sellMarket'));
  await page.click('#limitTab');await page.fill('#limitEntry','98.12');
  assert(await page.isDisabled('#submitLimit'));
});

test('保本预览随金额变动，点击前不改止损，切回自定义品种保留周期和金额',async t=>{
  const page=await preview(t);
  await openChart(page,'DE40.cash');
  await page.click('#tradeTab');await page.click('#holdingTab');
  const planned=()=>page.locator('#positionsBody .proposedStop').allTextContents();
  assert.deepEqual(await planned(),['拟推止损 99.70','拟推止损 100.18']);
  await page.fill('#beAmount','2.50');
  assert.deepEqual(await planned(),['拟推止损 99.85','拟推止损 100.12']);
  assert(await page.evaluate(()=>scoped().every(r=>!r.sl)));
  await page.click('#beApply');
  assert.deepEqual(await planned(),[]);
  assert.deepEqual(await page.evaluate(()=>scoped().map(r=>r.sl??null)),[99.85,100.12,null]);
  await page.selectOption('#period','M12');
  await page.reload();
  await openChart(page,'DE40.cash');
  await page.click('#tradeTab');await page.click('#holdingTab');
  assert.equal(await page.inputValue('#period'),'M12');
  assert.equal(await page.inputValue('#beAmount'),'2.50');
  assert.deepEqual(await planned(),['拟推止损 99.85','拟推止损 100.12']);
});

test('推保本在不同报价精度、跳值、手数和半跳均价下选择最接近目标的有效价位',async t=>{
  const page=await preview(t);
  const result=await page.evaluate(()=>{
    let count=0;
    // 参考计算用整数美分和百万分之一美元，不依赖界面的价格取整方式。
    const cases=[[2,1,1000000],[2,25,1250000],[5,1,1000000],[3,5,130000],[1,5,5000000],
      [2,1,10000],[8,1,100000000],[2,1,50000000],[2,5,312500],[5,10,5500]];
    for(const [digits,tickPoints,micros] of cases){
      const factor=10**digits,base=2000000;
      const info={symbol:'grid',factor,tickPoints,tickSize:tickPoints/factor,tickValue:micros/1e6,stopsLevel:0,freezeLevel:0};
      for(const side of [1,-1])for(const volume of [1,2,3,7,10,11,17,25,29,33,50,51,75,100,105,399,1000,10000]){
        for(const cents of [0,1,2,3,4,6,10,25,30,50,55,90,99,100,101,105,212,233,250,310,990,1250,2501,10000]){
          for(const half of [0,1]){
            const numerator=2*cents*1000000+side*half*volume*micros;
            const grid=base+side*Math.ceil(numerator/(2*volume*micros));
            const row={symbol:info.symbol,side,open:(base+.5*half)*tickPoints/factor,lots:volume/100};
            info.last=(grid+10*side)*tickPoints/factor;
            info.ask=(grid+10*side+2)*tickPoints/factor;
            const expected=grid*tickPoints/factor,found=protectiveStop(row,cents,info);
            if(found.sl!==expected)return {row,cents,expected,found,info};
            count++;
          }
        }
      }
    }
    return count;
  });
  assert.equal(result,17280);
});

test('高精度报价下正金额至少向盈利方向移动一跳，0 金额停在开仓价',async t=>{
  const page=await preview(t);
  const results=await page.evaluate(()=>{
    const m={symbol:'INDEX.8',last:99999,ask:100001,tickSize:1e-8,tickPoints:1,tickValue:100,factor:1e8,stopsLevel:0,freezeLevel:0};
    return [1,-1].flatMap(side=>{
      const row={symbol:m.symbol,side,lots:100,open:100000-2*side};
      return [100,0].map(cents=>protectiveStop(row,cents,m).sl);
    });
  });
  assert.deepEqual(results,[99998.00000001,99998,100001.99999999,100002]);
});

test('浏览器禁用本地存储时，窗口切换仍保留本次会话各品种的保本金额',async t=>{
  const page=await preview(t);
  await page.addInitScript(()=>Object.defineProperty(window,'localStorage',{get(){throw new Error('禁止本地存储')}}));
  await page.reload();await page.click('#tradeTab');
  await page.fill('#beAmount','3.14');
  await chartWindow(page,'GBPUSD');
  assert.equal(await page.inputValue('#beAmount'),'1.00');
  await chartWindow(page,'XAUUSD');
  assert.equal(await page.inputValue('#beAmount'),'3.14');
});

test('窄屏大字号下能同时看到持仓、保本操作和周期栏，盈亏比控件不被面板遮挡',async t=>{
  const page=await preview(t);
  await page.click('#preferences');await page.check('#large');await page.click('#settings .back');
  await page.click('#tradeTab');
  for(const [width,height] of [[375,720],[320,550],[420,820]]){
    await page.setViewportSize({width,height});
    await page.waitForFunction(w=>document.querySelector('#priceChart').width===Math.round(w*devicePixelRatio),width);
    await page.click('#holdingTab');
    const bounds=q=>page.locator(q).first().boundingBox();
    const box=await bounds('#ea'),row=await bounds('#positionsBody [data-ticket]');
    const bar=await bounds('#breakEven'),periods=await bounds('#timeframes');
    assert(row.y+row.height<=bar.y+1,'首笔持仓应完整可见 '+width);
    assert(bar.y+bar.height<=periods.y+1);
    assert(box.y+box.height<=(await bounds('#chartWindows')).y);
    await page.click('#planTab');
    assert.deepEqual(await bounds('#ea'),box);
    for(const id of ['#tpLine span','#slLine span','#placeLimit']){
      const control=await bounds(id);
      assert(control.y>=0&&control.y+control.height<=box.y,'图上控件应位于面板上方 '+id+' '+width);
    }
  }
});

test('平黄金只结算对应持仓且不撤挂单',async t=>{
  const page=await preview(t);
  assert.equal(await page.innerText('#balance'),'12,846.20');
  assert.equal(await page.innerText('#realized'),'+526.40');
  await page.click('[data-days="1"]');
  assert.equal(await page.innerText('#realized'),'+326.40');
  const equity=await page.innerText('#equity');
  await page.click('#tradeTab');await page.click('#limitTab');await page.click('#submitLimit');
  await page.click('#holdingTab');
  assert.equal(await page.locator('.single').count(),2);
  await page.click('#quickTab');await page.click('#closeAll');
  assert.match(await page.innerText('#confirmDetails'),/61\.30/);
  await page.click('#confirmClose');await page.click('#statsTab');
  assert.equal(await page.innerText('#balance'),'12,907.50');
  assert.equal(await page.innerText('#equity'),equity);
  assert.equal(await page.innerText('#realized'),'+387.70');
  await page.click('#tradeTab');
  assert.doesNotMatch(await page.innerText('#positionsBody'),/BTCUSD|EURUSD/);
  assert.equal(await page.locator('.single').count(),0);
  await page.click('#ordersTab');
  assert.equal(await page.locator('[data-cancel]').count(),1);
  await chartWindow(page,'BTCUSD');await page.click('#holdingTab');
  assert.match(await page.innerText('#positionsBody'),/BTCUSD/);
  assert.equal(await page.innerText('#totalPnl'),'+16.20 USD');
});

test('市价买入使用 Ask，切换品种取消待确认操作',async t=>{
  const page=await preview(t);
  await page.click('#tradeTab');await page.click('#buyMarket');
  assert.match(await page.innerText('#orderDetails'),/2648\.68/);
  await page.click('#confirmMarket');await page.click('#holdingTab');
  assert.match(await page.innerText('#positionsBody'),/-1\.80/);
  await page.click('#marketTab');await page.click('#sellMarket');
  await chartWindow(page,'BTCUSD');
  assert.equal(await page.isVisible('#marketCheck'),false);
  assert.equal(await page.innerText('#holdingCount'),'1');
  await chartWindow(page,'XAUUSD');
  assert.equal(await page.innerText('#holdingCount'),'3');
});

test('手填限价转图上计划，拖动识别方向，错误限价不允许提交',async t=>{
  const page=await preview(t);
  const ohlc=await page.innerText('#ohlc');
  await page.click('#tradeTab');await page.click('#limitTab');
  await page.fill('#limitEntry','2649');
  assert(await page.isDisabled('#submitLimit'));
  await page.fill('#limitEntry','2646');await page.fill('#limitSL','2643.50');await page.fill('#limitTP','2651');
  await page.click('#limitChart');
  assert.equal(await page.innerText('#ohlc'),ohlc);
  assert.equal(await page.innerText('#ratio'),'1 : 2.00');
  const stop=await page.locator('#slLine').boundingBox();
  await page.mouse.move(stop.x+8,stop.y+13);
  await page.mouse.down();await page.mouse.move(stop.x+8,stop.y-130,{steps:6});await page.mouse.up();
  assert.match(await page.innerText('#orderType'),/Sell Limit/);
  assert(await page.isDisabled('#placeLimit'));
  await page.click('#resetPlan');await page.click('#placeLimit');
  assert.match(await page.innerText('#pendingList'),/2646\.00/);
  await chartWindow(page,'BTCUSD');
  await page.fill('#sl','95435.05');
  assert.equal(await page.innerText('#loss'),'-23.77');
});

test('各主题默认指标色与图表背景对比度至少为 4.5，主题间没有重复色组',async t=>{
  const page=await preview(t);
  const palettes=await page.evaluate(()=>themeOrder.map(key=>{
    chooseTheme(key);
    const background=getComputedStyle(document.documentElement).getPropertyValue('--chart').trim();
    return {key,background,...indicatorPalette()};
  }));
  function luminance(hex){
    const rgb=hex.slice(1);
    const channels=(rgb.length===3?rgb.split('').map(c=>c+c):rgb.match(/../g)).map(c=>{
      const s=parseInt(c,16)/255;
      return s<=0.04045?s/12.92:((s+0.055)/1.055)**2.4;
    });
    return channels[0]*0.2126+channels[1]*0.7152+channels[2]*0.0722;
  }
  for(const family of ['ema','ma','bb']){
    const groups=new Set();
    for(const palette of palettes){
      assert.equal(palette[family].length,family==='bb'?3:6);
      groups.add(palette[family].join(','));
      for(const hex of palette[family]){
        const a=luminance(hex),b=luminance(palette.background);
        assert((Math.max(a,b)+.05)/(Math.min(a,b)+.05)>=4.5,palette.key+' '+family+' '+hex);
      }
    }
    assert.equal(groups.size,palettes.length);
  }
});

test('主题带动所有指标换色，手动颜色只影响当前主题',async t=>{
  const page=await preview(t);
  await page.click('#indicatorsTab');
  const colors=()=>page.locator('.indLine input[type=color]').evaluateAll(inputs=>inputs.map(el=>el.value));
  for(const family of ['ema','ma','bb']){
    await page.click('[data-kind='+family+']');
    const before=await colors();
    await page.click('#cycleTheme');
    const after=await colors();
    assert(before.every((hex,i)=>hex!==after[i]),family);
  }
  await page.click('#preferences');await page.click('[data-palette=tv]');await page.click('#settings .back');
  const custom=page.locator('.indLine input[type=color]').first();
  await custom.fill('#ffe18a');
  await page.click('#cycleTheme');
  assert.notEqual(await custom.inputValue(),'#ffe18a');
  await page.click('#preferences');await page.click('[data-palette=tv]');await page.click('#settings .back');
  assert.equal(await custom.inputValue(),'#ffe18a');
  await page.reload();await page.click('#indicatorsTab');await page.click('[data-kind=bb]');
  assert.equal(await custom.inputValue(),'#ffe18a');
});

test('均线与布林带计算及指标偏好独立于外观重置',async t=>{
  const page=await preview(t);
  const values=await page.evaluate(()=>{
    const input=[2,4,6,11];
    const bands=bollinger(Array.from({length:20},(_,i)=>i+1));
    return [movingAverage(input,3,false).at(-1),movingAverage(input,3,true).at(-1),bands.upper.at(-1),bands.lower.at(-1)];
  });
  assert.deepEqual(values,[7,7.5,10.5+2*Math.sqrt(33.25),10.5-2*Math.sqrt(33.25)]);
  await page.click('#indicatorsTab');
  const lengths=page.locator('#indicatorRows input[type=number]');
  assert.equal(await lengths.count(),6);
  await lengths.first().fill('36');
  await page.click('#cycleTheme');await page.click('#preferences');await page.click('#defaults');
  await page.reload();await page.click('#indicatorsTab');
  assert.equal(await lengths.first().inputValue(),'36');
  await page.click('[data-kind=ma]');
  assert.equal(await lengths.count(),6);
});

test('面板默认不显示操作教程，输入无效时显示对应错误',async t=>{
  const page=await preview(t);
  for(const id of ['statsTab','tradeTab','limitTab','planTab','holdingTab','ordersTab','indicatorsTab','quickTab']){
    await page.click('#'+id);
    assert.equal(await page.locator('#ea .hint:visible,#ea [role="status"]:not(#beSummary):visible,#statsNote:visible').count(),0,id);
    assert.equal(await page.innerText('#demoTag'),'模拟');
    if(await page.isVisible('#beSummary'))assert.match(await page.innerText('#beSummary'),/^可推 1 笔 · 浮盈不足 1 笔$/);
  }
  await page.click('#tradeTab');await page.click('#limitTab');
  await page.fill('#limitEntry','2660');
  assert(await page.isVisible('#limitHint'));
  await page.fill('#limitEntry','2646');
  assert(await page.isHidden('#limitHint'));
  await page.click('#planTab');
  await page.fill('#qty','0');
  assert(await page.isVisible('#planHint'));
  await page.fill('#qty','0.10');
  assert(await page.isHidden('#planHint'));
});
