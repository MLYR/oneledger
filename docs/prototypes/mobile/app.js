(function (P) {
  var D = P.DATA;
  var C = P.Chart;
  var Det = P.Details;

  function r2(n) { return Math.round(n * 100) / 100; }
  function esc(s) { return String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); }
  function acctName(id) { var a = D.accounts.find(function (x) { return x.id === id; }); return a ? a.name : id; }
  function ymOf(ds) { return ds.slice(0, 7); }
  function lastDayOfMonth(ym) {
    var p = ym.split('-'); var y = Number(p[0]), m = Number(p[1]);
    var end = ym + '-' + String(new Date(y, m, 0).getDate()).padStart(2, '0');
    return end > D.today ? D.today : end;
  }
  function shiftYm(ym, delta) {
    var p = ym.split('-'); var dt = new Date(Number(p[0]), Number(p[1]) - 1 + delta, 1);
    var res = dt.getFullYear() + '-' + String(dt.getMonth() + 1).padStart(2, '0');
    if (res < '2026-10') return '2026-10';
    if (res > '2026-12') return '2026-12';
    return res;
  }
  function makeRange() { return { preset: 'this_month', start: '2026-12-01', end: D.today, calMonth: '2026-12', customOpen: false }; }
  function weekdayLabel(ds) {
    var w = ['周日', '周一', '周二', '周三', '周四', '周五', '周六'];
    return w[new Date(ds + 'T00:00:00').getDay()];
  }
  function weekStartOf(ds) {
    var dt = new Date(ds + 'T00:00:00');
    var dow = dt.getDay(); var diff = dow === 0 ? -6 : 1 - dow;
    dt.setDate(dt.getDate() + diff);
    return dt.getFullYear() + '-' + String(dt.getMonth() + 1).padStart(2, '0') + '-' + String(dt.getDate()).padStart(2, '0');
  }
  function weekEndOf(ws) {
    var dt = new Date(ws + 'T00:00:00'); dt.setDate(dt.getDate() + 6);
    var s = dt.getFullYear() + '-' + String(dt.getMonth() + 1).padStart(2, '0') + '-' + String(dt.getDate()).padStart(2, '0');
    return s > D.today ? D.today : s;
  }

  var state = {
    tab: 'overview',          // overview | ledger | accounts | settings
    overviewSub: 'home',      // home | asset | invest | expense
    assetView: 'calendar',    // calendar | curve
    assetMetric: 'all',       // all | netWorth | invest | cash
    investView: 'calendar',   // calendar | curve
    investMarket: 'all',      // all | a | us | qdii | crypto
    expenseView: 'calendar',  // calendar | curve
    expenseMode: 'both',      // both | expense | income | net
    expenseCat: '',           // 环形图下钻的一级分类
    ledgerSub: 'book',        // book | invest
    bookSub: 'tx',            // tx | budget | recurring
    investSub: 'stock',       // stock | fund | crypto | futures
    stockFilter: 'all',       // all | a | us
    futuresSub: 'pos',        // pos | trades | incomes
    ledgerFilterCat: '',
    collapsedWeeks: {},       // { weekStart: true }
    accountGroup: 'all',
    showArchived: false,
    acctDetailView: 'calendar',
    acctFilterByDay: false,
    holdingCalMonth: '2026-12',
    selectedDate: D.today,
    secPage: null,            // null | holding | account | theme | auto | exchange | lock
    detailId: null,
    prevTab: 'ledger',
    theme: 'light',
    pnlScheme: 'cn',
    privacy: false,
    offline: false,
    biometricOn: true,
    showPnlSplit: false,
    outbox: [],
    overlay: null,
    entryDraft: null,
    tradeDraft: null,
    ranges: {
      asset: makeRange(),
      invest: makeRange(),
      expense: makeRange(),
      ledger: makeRange(),
      acct_detail: makeRange()
    }
  };

  function money(v, opts) { opts = opts || {}; opts.privacy = state.privacy; return C.fmtMoney(v, opts); }
  function toast(msg) {
    var host = document.getElementById('toast-host');
    host.innerHTML = '';
    var el = document.createElement('div'); el.className = 'toast'; el.textContent = msg;
    host.appendChild(el);
    setTimeout(function () { if (el.parentNode) el.parentNode.removeChild(el); }, 1800);
  }

  function applyPreset(scope, preset) {
    var rng = state.ranges[scope];
    rng.preset = preset;
    if (preset === 'this_month') { rng.start = '2026-12-01'; rng.end = D.today; rng.calMonth = '2026-12'; rng.customOpen = false; }
    else if (preset === 'last_month') { rng.start = '2026-11-01'; rng.end = '2026-11-30'; rng.calMonth = '2026-11'; rng.customOpen = false; }
    else if (preset === '7d') { rng.start = '2026-12-20'; rng.end = D.today; rng.calMonth = '2026-12'; rng.customOpen = false; }
    else if (preset === '30d') { rng.start = '2026-11-27'; rng.end = D.today; rng.calMonth = '2026-12'; rng.customOpen = false; }
    else if (preset === 'custom') { rng.customOpen = !rng.customOpen; }
    if (state.selectedDate < rng.start || state.selectedDate > rng.end) state.selectedDate = rng.end;
  }

  function renderDateRangeBar(scope) {
    var rng = state.ranges[scope];
    var presets = [['this_month', '本月'], ['last_month', '上月'], ['7d', '近7天'], ['30d', '近30天'], ['custom', '自定义']];
    var chips = presets.map(function (p) {
      return '<button type="button" class="chip' + (rng.preset === p[0] ? ' active' : '') + '" data-range-scope="' + scope + '" data-range-preset="' + p[0] + '">' + p[1] + '</button>';
    }).join('');
    var custom = rng.customOpen
      ? '<div class="range-custom"><input type="date" id="rc-start-' + scope + '" min="' + D.minDate + '" max="' + D.today + '" value="' + rng.start + '"/><span class="xs muted">至</span>' +
        '<input type="date" id="rc-end-' + scope + '" min="' + D.minDate + '" max="' + D.today + '" value="' + rng.end + '"/>' +
        '<button type="button" class="btn-xs" data-apply-range="' + scope + '">应用</button></div>'
      : '';
    return '<div class="range-bar"><div class="range-top"><div class="chips">' + chips + '</div><span class="range-text mono">' + rng.start.slice(5) + '~' + rng.end.slice(5) + '</span></div>' + custom + '</div>';
  }

  function datesInRange(scope) {
    var rng = state.ranges[scope];
    return Object.keys(D.snapshots).filter(function (d) { return d >= rng.start && d <= rng.end; }).sort();
  }
  function txInRange(start, end) {
    return D.transactions.filter(function (t) { return t.date >= start && t.date <= end; });
  }

  // 左上角动态标题（在哪个页面就显示什么）
  function getHeaderTitle() {
    if (state.secPage === 'holding') {
      var h = D.holdings.find(function (x) { return x.id === state.detailId; });
      return { title: h ? h.name : '持仓详情', back: true, badge: '详情' };
    }
    if (state.secPage === 'account') {
      var a = D.accounts.find(function (x) { return x.id === state.detailId; });
      return { title: a ? a.name : '账户详情', back: true, badge: '账户' };
    }
    if (state.secPage === 'theme') return { title: '外观与材质', back: true, badge: '设置' };
    if (state.secPage === 'auto') return { title: '自动记账中心', back: true, badge: 'Android' };
    if (state.secPage === 'exchange') return { title: '交易所同步', back: true, badge: '只读' };
    if (state.secPage === 'lock') return { title: '登录与锁屏', back: true, badge: '预览' };
    if (state.tab === 'overview') return { title: { home: '首页', asset: '资产总览', invest: '投资统计', expense: '收支统计' }[state.overviewSub], back: false, badge: '总览' };
    if (state.tab === 'ledger') {
      if (state.ledgerSub === 'book') return { title: { tx: '消费账本', budget: '月度预算', recurring: '周期账单' }[state.bookSub], back: false, badge: '账本' };
      return { title: { stock: '股票持仓', fund: '基金持仓', crypto: '虚拟货币', futures: '合约持仓' }[state.investSub], back: false, badge: '投资' };
    }
    if (state.tab === 'accounts') return { title: '账户资产', back: false, badge: '' };
    return { title: '系统设置', back: false, badge: '' };
  }

  function computeTotals() {
    var cash = r2(D.accounts.filter(function (a) { return !a.archived && a.group === 'cash'; }).reduce(function (s, a) { return s + a.balance; }, 0));
    var debt = r2(D.accounts.filter(function (a) { return !a.archived && a.group === 'credit'; }).reduce(function (s, a) { return s + Math.abs(a.balance); }, 0));
    var investHold = r2(D.holdings.reduce(function (s, h) { return s + h.valueCny; }, 0));
    var invest = r2(investHold + D.futures.netEquityCny);
    var dayPnl = r2(D.holdings.reduce(function (s, h) { return s + h.dayPnl; }, 0) + D.futures.dayPnl);
    var yestPnl = r2(D.holdings.reduce(function (s, h) { return s + h.yesterdayPnl; }, 0));
    var holdPnl = r2(D.holdings.reduce(function (s, h) { return s + h.holdingPnl; }, 0) + D.futures.unrealizedPnl);
    return { cash: cash, debt: debt, invest: invest, netWorth: r2(cash + invest - debt), dayPnl: dayPnl, yestPnl: yestPnl, holdPnl: holdPnl };
  }

  function marketPnlOf(row, market) {
    if (market === 'a') return row.a;
    if (market === 'us') return row.us;
    if (market === 'qdii') return row.qdii;
    if (market === 'crypto') return r2(row.cryptoSpot + row.cryptoFutures);
    return row.total;
  }

  function renderOverviewTabs() {
    return '<div class="seg" role="tablist">' + [['home', '首页'], ['asset', '总览'], ['invest', '投资'], ['expense', '收支']].map(function (it) {
      return '<button type="button" class="' + (state.overviewSub === it[0] ? 'active' : '') + '" data-ov-sub="' + it[0] + '">' + it[1] + '</button>';
    }).join('') + '</div>';
  }

  // ---------- 1.1 首页（新增近期流水） ----------
  function renderHome() {
    var tot = computeTotals();
    var mTx = txInRange('2026-12-01', D.today);
    var mExp = r2(mTx.filter(function (t) { return t.type === 'expense'; }).reduce(function (s, t) { return s + t.amount; }, 0));
    var mInc = r2(mTx.filter(function (t) { return t.type === 'income'; }).reduce(function (s, t) { return s + t.amount; }, 0));
    var bPct = Math.min(100, Math.round((mExp / D.budgets.total) * 100));
    var last20 = Object.keys(D.snapshots).sort().slice(-20).map(function (k) { return D.snapshots[k].netWorth; });
    var gross = r2(tot.cash + tot.invest);
    var recentTx = D.transactions.slice().sort(function (a, b) { return (b.date + b.time).localeCompare(a.date + a.time); }).slice(0, 5);
    var topHoldings = D.holdings.slice().sort(function (a, b) { return Math.abs(b.dayPnl) - Math.abs(a.dayPnl); }).slice(0, 3);

    var byCat = { stock: 0, fund: 0, crypto: D.futures.netEquityCny };
    D.holdings.forEach(function (h) { byCat[h.category] = r2(byCat[h.category] + h.valueCny); });
    var alloc = [
      { label: '股票', val: byCat.stock, color: 'var(--c-us)', target: 'stock' },
      { label: '现金', val: tot.cash, color: 'var(--c-cash)', target: 'accounts' },
      { label: '虚拟币', val: byCat.crypto, color: 'var(--c-crypto)', target: 'crypto' },
      { label: '基金', val: byCat.fund, color: 'var(--c-qdii)', target: 'fund' }
    ];

    return '<div class="card card-click" data-action="go-asset-curve">' +
      '<div class="row"><span class="xs muted">总净资产 (CNY)</span><span class="badge badge-primary">已实时 · 点看曲线</span></div>' +
      '<div class="row" style="margin-top:4px;align-items:flex-end">' +
        '<div><div class="hero-val mono">' + money(tot.netWorth) + '</div>' +
        '<div class="xs muted mono" style="margin-top:4px;line-height:1.5">昨日收益 <span class="' + (tot.yestPnl >= 0 ? 'up' : 'down') + '">' + money(tot.yestPnl, { signed: true }) + '</span><br/>今日收益 <span class="badge">估</span> <span class="' + (tot.dayPnl >= 0 ? 'up' : 'down') + '">' + money(tot.dayPnl, { signed: true }) + '</span></div></div>' +
        C.renderMiniLine(last20, 'var(--primary)') +
      '</div>' +
      '<div class="row xs muted" style="margin-top:8px;padding-top:8px;border-top:1px solid var(--border)"><span>总资产 <b class="mono">' + money(gross) + '</b></span><span>负债 <b class="mono">−' + money(tot.debt) + '</b> <span class="badge badge-warn">待还</span></span></div></div>' +

      '<div class="grid-2">' +
        '<button type="button" class="card card-click" style="text-align:left" data-ov-sub="expense"><div class="row"><span class="xs muted">本月收支</span><span class="xs" style="color:var(--primary)">详情 ›</span></div><div class="sm b mono" style="margin-top:4px">支 ' + money(mExp, { decimals: 0 }) + '</div><div class="xs income mono">收 ' + money(mInc, { decimals: 0 }) + '</div></button>' +
        '<button type="button" class="card card-click" style="text-align:left" data-action="go-budget"><div class="row"><span class="xs muted">月度预算</span><span class="xs mono">' + bPct + '%</span></div><div class="sm b mono" style="margin-top:4px">余 ' + money(D.budgets.total - mExp, { decimals: 0 }) + '</div><div class="progress" style="margin-top:6px"><span style="width:' + bPct + '%;background:' + (bPct > 85 ? 'var(--warning)' : 'var(--primary)') + '"></span></div></button>' +
      '</div>' +

      '<div class="card"><div class="card-head"><span class="card-title">资产分布</span><button type="button" class="card-link" data-action="go-accounts">管理账户 ›</button></div>' +
        '<div class="bar-seg">' + alloc.map(function (it) { return '<button type="button" style="width:' + ((it.val / gross) * 100).toFixed(1) + '%;background:' + it.color + '" data-alloc-go="' + it.target + '"></button>'; }).join('') + '</div>' +
        '<div class="chips" style="margin-top:7px">' + alloc.map(function (it) { return '<button type="button" class="chip" data-alloc-go="' + it.target + '"><i class="dot" style="background:' + it.color + '"></i>' + it.label + ' ' + Math.round((it.val / gross) * 100) + '%</button>'; }).join('') + '</div></div>' +

      '<div class="card"><div class="card-head"><span class="card-title">近期流水</span><button type="button" class="card-link" data-action="go-book-tx">全部流水 ›</button></div>' +
        recentTx.map(function (t) {
          return '<button type="button" class="list-item" data-open-tx="' + t.id + '">' +
            '<div class="list-main"><div class="list-title">' + esc(t.category) + ' · ' + esc(t.sub) + (t.offline ? ' <span class="badge badge-warn">待同步</span>' : '') + '</div>' +
            '<div class="list-sub">' + t.date.slice(5) + ' ' + t.time + ' · ' + esc(t.note || '无备注') + ' · ' + acctName(t.accountId) + '</div></div>' +
            '<div class="list-right mono sm b ' + (t.type === 'income' ? 'income' : t.type === 'transfer' ? 'muted' : '') + '">' + (t.type === 'income' ? '+' : t.type === 'transfer' ? '⇄' : '−') + money(t.amount) + '</div></button>';
        }).join('') + '</div>' +

      '<div class="card"><div class="card-head"><span class="card-title">持仓异动 Top 3</span><button type="button" class="card-link" data-action="go-stocks">全部持仓 ›</button></div>' +
        topHoldings.map(function (h) {
          return '<button type="button" class="list-item" data-open-holding="' + h.id + '">' +
            '<div class="list-main"><div class="list-title">' + esc(h.name) + '</div><div class="list-sub">' + Det.categoryBadge(h) + ' <span class="mono">' + h.code + ' · ' + money(h.valueCny, { decimals: 0 }) + '</span></div></div>' +
            '<div class="list-right"><div class="mono sm b ' + (h.dayPnl >= 0 ? 'up' : 'down') + '">' + money(h.dayPnl, { signed: true, decimals: 0 }) + '</div><div class="xs mono ' + (h.dayPct >= 0 ? 'up' : 'down') + '">' + (h.dayPct >= 0 ? '+' : '') + h.dayPct + '%</div></div></button>';
        }).join('') + '</div>' +

      '<div class="card"><div class="card-head"><span class="card-title">待处理提醒</span><button type="button" class="card-link" data-action="go-recurring">周期账单 ›</button></div>' +
        D.recurring.slice(0, 2).map(function (r) {
          return '<div class="list-item"><div class="list-main"><div class="list-title">' + esc(r.title) + ' <span class="badge badge-warn">' + r.dueDays + '天后</span></div><div class="list-sub mono">' + money(r.amount) + '</div></div>' +
            '<button type="button" class="btn-xs" data-prefill-rec="' + r.id + '">' + (r.type === 'transfer' ? '一键还款' : '立即记账') + '</button></div>';
        }).join('') + '</div>';
  }

  // ---------- 1.2 资产总览（可选范围 + 完整周跨月日历 + 纯曲线） ----------
  function renderAssetOverview() {
    var rng = state.ranges.asset;
    var rDates = datesInRange('asset');
    if (!rDates.length) return renderDateRangeBar('asset') + '<div class="card xs muted">当前范围无快照数据</div>';
    var firstSnap = D.snapshots[rDates[0]], lastSnap = D.snapshots[rDates[rDates.length - 1]];
    var delta = r2(lastSnap.netWorth - firstSnap.netWorth);
    var hi = Math.max.apply(null, rDates.map(function (d) { return D.snapshots[d].netWorth; }));
    var lo = Math.min.apply(null, rDates.map(function (d) { return D.snapshots[d].netWorth; }));
    var ym = rng.calMonth.split('-');

    var body = state.assetView === 'calendar'
      ? '<div class="card"><div class="card-head"><span class="card-title">每日总资产变化日历</span><span class="xs muted">点上月日期自动跳月</span></div>' +
          C.renderCalendar({ year: Number(ym[0]), month: Number(ym[1]), map: D.snapshots, selectedDate: state.selectedDate, kind: 'asset', scope: 'asset', today: D.today, privacy: state.privacy }) + '</div>'
      : '<div class="card"><div class="chips" style="margin-bottom:7px">' +
          [['all', '全部对比'], ['netWorth', '净资产'], ['invest', '投资'], ['cash', '现金']].map(function (x) { return '<button type="button" class="chip' + (state.assetMetric === x[0] ? ' active' : '') + '" data-asset-metric="' + x[0] + '">' + x[1] + '</button>'; }).join('') +
        '</div>' +
        C.renderLineChart({
          dates: rDates,
          series: (state.assetMetric === 'all' || state.assetMetric === 'netWorth' ? [{ label: '净资产', color: 'var(--c-a)', values: rDates.map(function (d) { return D.snapshots[d].netWorth; }) }] : [])
            .concat(state.assetMetric === 'all' || state.assetMetric === 'invest' ? [{ label: '投资', color: 'var(--c-qdii)', values: rDates.map(function (d) { return D.snapshots[d].invest; }) }] : [])
            .concat(state.assetMetric === 'all' || state.assetMetric === 'cash' ? [{ label: '现金', color: 'var(--c-cash)', values: rDates.map(function (d) { return D.snapshots[d].cash; }) }] : []),
          selectedDate: state.selectedDate, scope: 'asset', privacy: state.privacy
        }) + '</div>';

    var snap = D.snapshots[state.selectedDate] || lastSnap;
    return renderDateRangeBar('asset') +
      '<div class="seg"><button type="button" class="' + (state.assetView === 'calendar' ? 'active' : '') + '" data-asset-view="calendar">日历统计</button><button type="button" class="' + (state.assetView === 'curve' ? 'active' : '') + '" data-asset-view="curve">曲线统计</button></div>' +
      '<div class="kpi-row-4">' +
        '<div class="kpi-box"><div class="kpi-label">期末净资产</div><div class="kpi-val mono">' + C.fmtCompact(lastSnap.netWorth, { privacy: state.privacy }) + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">区间净增</div><div class="kpi-val mono ' + (delta >= 0 ? 'up' : 'down') + '">' + C.fmtCompact(delta, { signed: true, privacy: state.privacy }) + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">区间最高</div><div class="kpi-val mono">' + C.fmtCompact(hi, { privacy: state.privacy }) + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">区间最低</div><div class="kpi-val mono">' + C.fmtCompact(lo, { privacy: state.privacy }) + '</div></div>' +
      '</div>' + body +
      '<div class="card"><div class="card-head"><span class="card-title">' + snap.date + ' 资产快照</span><span class="mono sm b ' + (snap.delta >= 0 ? 'up' : 'down') + '">' + money(snap.delta, { signed: true }) + '</span></div>' +
        '<div class="grid-3"><div class="kpi-box"><div class="kpi-label">现金账户</div><div class="kpi-val mono">' + money(snap.cash, { decimals: 0 }) + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">投资总资产</div><div class="kpi-val mono">' + money(snap.invest, { decimals: 0 }) + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">负债合计</div><div class="kpi-val mono">−' + money(snap.debt, { decimals: 0 }) + '</div></div></div>' +
        '<div class="row" style="margin-top:8px"><button type="button" class="btn-outline" style="flex:1" data-jump-invest-day="' + snap.date + '">看当日投资收益 ›</button><button type="button" class="btn-outline" style="flex:1" data-jump-exp-day="' + snap.date + '">看当日收支 ›</button></div></div>';
  }

  // ---------- 1.3 投资统计（可选范围 + 完整周跨月日历 + 纯曲线 + 持仓盈亏排行） ----------
  function renderInvestStats() {
    var rng = state.ranges.invest;
    var rDates = datesInRange('invest');
    var sum = 0, wins = 0, trading = 0, winSum = 0, lossSum = 0, peak = 0, cur = 0, maxDd = 0, cumVals = [];
    rDates.forEach(function (d) {
      var row = D.investDaily[d]; var v = marketPnlOf(row, state.investMarket);
      if (!row.nonTrading) { trading++; sum = r2(sum + v); if (v > 0) { wins++; winSum += v; } else if (v < 0) lossSum += Math.abs(v); }
      cur = r2(cur + v); peak = Math.max(peak, cur); maxDd = Math.min(maxDd, cur - peak); cumVals.push(cur);
    });
    var calMap = {};
    Object.keys(D.investDaily).forEach(function (d) {
      var row = D.investDaily[d];
      calMap[d] = { val: marketPnlOf(row, state.investMarket), nonTrading: row.nonTrading, cryptoOnlyWeekend: row.cryptoOnlyWeekend };
    });
    var ym = rng.calMonth.split('-');
    var body = state.investView === 'calendar'
      ? '<div class="card"><div class="card-head"><span class="card-title">每日收益日历</span><span class="xs muted">币=周末加密 · 休=休市</span></div>' +
          C.renderCalendar({ year: Number(ym[0]), month: Number(ym[1]), map: calMap, selectedDate: state.selectedDate, kind: 'invest', scope: 'invest', today: D.today, privacy: state.privacy }) + '</div>'
      : '<div class="card"><div class="card-head"><span class="card-title">累计收益曲线</span><span class="xs muted">' + rng.start.slice(5) + ' ~ ' + rng.end.slice(5) + '</span></div>' +
          C.renderLineChart({ dates: rDates, series: [{ label: '累计收益', color: 'var(--c-qdii)', values: cumVals }], selectedDate: state.selectedDate, scope: 'invest', privacy: state.privacy }) + '</div>';

    var dayRow = D.investDaily[state.selectedDate] || D.investDaily[D.today];
    var rank = D.holdings.slice().sort(function (a, b) { return (b.holdingPnl + b.realizedPnl + b.dividendTotal) - (a.holdingPnl + a.realizedPnl + a.dividendTotal); }).slice(0, 4);

    return renderDateRangeBar('invest') +
      '<div class="seg"><button type="button" class="' + (state.investView === 'calendar' ? 'active' : '') + '" data-inv-view="calendar">日历统计</button><button type="button" class="' + (state.investView === 'curve' ? 'active' : '') + '" data-inv-view="curve">曲线统计</button></div>' +
      '<div class="chips">' + [['all', '全部'], ['a', 'A股'], ['us', '美股'], ['qdii', 'QDII'], ['crypto', '虚拟币']].map(function (m) {
        return '<button type="button" class="chip' + (state.investMarket === m[0] ? ' active' : '') + '" data-inv-mkt="' + m[0] + '">' + m[1] + '</button>';
      }).join('') + '</div>' +
      '<div class="kpi-row-4">' +
        '<div class="kpi-box"><div class="kpi-label">区间收益</div><div class="kpi-val mono ' + (sum >= 0 ? 'up' : 'down') + '">' + C.fmtCompact(sum, { signed: true, privacy: state.privacy }) + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">盈利日占比</div><div class="kpi-val mono">' + (trading ? Math.round((wins / trading) * 100) + '%' : '—') + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">赚亏比</div><div class="kpi-val mono">' + (lossSum > 0 ? (winSum / lossSum).toFixed(2) : '—') + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">最大回撤</div><div class="kpi-val mono down">' + C.fmtCompact(maxDd, { privacy: state.privacy }) + '</div></div>' +
      '</div>' + body +
      '<div class="card"><div class="card-head"><span class="card-title">' + dayRow.date + ' 当日收益明细</span><span class="mono sm b ' + (dayRow.total >= 0 ? 'up' : 'down') + '">' + money(dayRow.total, { signed: true }) + '</span></div>' +
        (dayRow.nonTrading ? '<div class="xs muted">当日为休市日，无股/基交易。</div>' :
          '<div class="chips">' + [['A股', dayRow.a], ['美股', dayRow.us], ['QDII', dayRow.qdii], ['现货', dayRow.cryptoSpot], ['合约', dayRow.cryptoFutures]].map(function (c) {
            return '<span class="badge ' + (c[1] > 0 ? 'up' : c[1] < 0 ? 'down' : '') + '">' + c[0] + ' <b class="mono">' + C.fmtCompact(c[1], { signed: true, privacy: state.privacy }) + '</b></span>';
          }).join('') + '</div>') +
        '<div class="row" style="margin-top:8px"><button type="button" class="btn-outline" style="flex:1" data-action="go-stocks">去股票持仓 ›</button><button type="button" class="btn-outline" style="flex:1" data-action="go-funds">去基金持仓 ›</button></div></div>' +
      '<div class="card"><div class="card-head"><span class="card-title">持仓盈亏排行</span><span class="xs muted">按累计赚亏金额 · 点看详情</span></div>' +
        rank.map(function (h) {
          var cum = r2(h.holdingPnl + h.realizedPnl + h.dividendTotal);
          return '<button type="button" class="list-item" data-open-holding="' + h.id + '"><div class="list-main"><div class="list-title">' + esc(h.name) + '</div><div class="list-sub">' + Det.categoryBadge(h) + '</div></div>' +
            '<div class="list-right mono sm b ' + (cum >= 0 ? 'up' : 'down') + '">' + money(cum, { signed: true, decimals: 0 }) + '</div></button>';
        }).join('') + '</div>';
  }

  // ---------- 1.4 收支统计（可选范围 + 完整周跨月日历 + 纯曲线） ----------
  function renderExpenseStats() {
    var rng = state.ranges.expense;
    var rDates = datesInRange('expense');
    var rTx = txInRange(rng.start, rng.end);
    var expTotal = r2(rTx.filter(function (t) { return t.type === 'expense'; }).reduce(function (s, t) { return s + t.amount; }, 0));
    var incTotal = r2(rTx.filter(function (t) { return t.type === 'income'; }).reduce(function (s, t) { return s + t.amount; }, 0));
    var netTotal = r2(incTotal - expTotal);
    var ym = rng.calMonth.split('-');

    var body = '';
    if (state.expenseView === 'calendar') {
      body = '<div class="card"><div class="card-head"><span class="card-title">每日收支日历</span><span class="xs muted">点上月日期自动跳月</span></div>' +
        C.renderCalendar({ year: Number(ym[0]), month: Number(ym[1]), map: D.snapshots, selectedDate: state.selectedDate, kind: 'expense', scope: 'expense', today: D.today, privacy: state.privacy }) + '</div>';
    } else {
      var series = [];
      if (state.expenseMode === 'both' || state.expenseMode === 'expense') series.push({ label: '日支出', color: 'var(--primary)', values: rDates.map(function (d) { return D.snapshots[d].expense; }) });
      if (state.expenseMode === 'both' || state.expenseMode === 'income') series.push({ label: '日收入', color: 'var(--income)', values: rDates.map(function (d) { return D.snapshots[d].income; }) });
      if (state.expenseMode === 'net') series.push({ label: '日结余', color: 'var(--c-qdii)', values: rDates.map(function (d) { return r2(D.snapshots[d].income - D.snapshots[d].expense); }) });
      body = '<div class="card"><div class="chips" style="margin-bottom:7px">' +
        [['both', '收支对比'], ['expense', '仅看支出'], ['income', '仅看收入'], ['net', '日结余']].map(function (m) {
          return '<button type="button" class="chip' + (state.expenseMode === m[0] ? ' active' : '') + '" data-exp-mode="' + m[0] + '">' + m[1] + '</button>';
        }).join('') + '</div>' +
        C.renderLineChart({ dates: rDates, series: series, selectedDate: state.selectedDate, scope: 'expense', privacy: state.privacy }) + '</div>';
    }

    var dayTx = D.transactions.filter(function (t) { return t.date === state.selectedDate; });
    var colors = ['var(--c-a)', 'var(--c-us)', 'var(--c-qdii)', 'var(--c-crypto)', 'var(--c-cash)'];
    var catMap = {};
    rTx.filter(function (t) { return t.type === 'expense'; }).forEach(function (t) {
      var k = state.expenseCat ? (t.category === state.expenseCat ? t.sub : null) : t.category;
      if (k) catMap[k] = r2((catMap[k] || 0) + t.amount);
    });
    var slices = Object.keys(catMap).sort(function (a, b) { return catMap[b] - catMap[a]; }).map(function (k, i) { return { key: k, label: k, value: catMap[k], color: colors[i % colors.length] }; });

    return renderDateRangeBar('expense') +
      '<div class="seg"><button type="button" class="' + (state.expenseView === 'calendar' ? 'active' : '') + '" data-exp-view="calendar">日历统计</button><button type="button" class="' + (state.expenseView === 'curve' ? 'active' : '') + '" data-exp-view="curve">曲线统计</button></div>' +
      '<div class="kpi-row-4">' +
        '<div class="kpi-box"><div class="kpi-label">总支出</div><div class="kpi-val mono">' + C.fmtCompact(expTotal, { privacy: state.privacy }) + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">总收入</div><div class="kpi-val mono income">' + C.fmtCompact(incTotal, { privacy: state.privacy }) + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">净结余</div><div class="kpi-val mono">' + C.fmtCompact(netTotal, { privacy: state.privacy }) + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">储蓄率</div><div class="kpi-val mono">' + (incTotal > 0 ? Math.round((netTotal / incTotal) * 100) + '%' : '—') + '</div></div>' +
      '</div>' + body +
      '<div class="card"><div class="card-head"><span class="card-title">' + state.selectedDate + ' 收支明细</span><button type="button" class="card-link" data-add-on-date="' + state.selectedDate + '">+ 补记该日</button></div>' +
        (dayTx.length ? dayTx.map(function (t) {
          return '<button type="button" class="list-item" data-open-tx="' + t.id + '"><div class="list-main"><div class="list-title">' + esc(t.category) + ' · ' + esc(t.sub) + '</div><div class="list-sub">' + esc(t.note) + ' · ' + acctName(t.accountId) + '</div></div>' +
            '<div class="list-right mono sm b ' + (t.type === 'income' ? 'income' : '') + '">' + (t.type === 'income' ? '+' : '−') + money(t.amount) + '</div></button>';
        }).join('') : '<div class="xs muted">当日暂无收支流水</div>') + '</div>' +
      '<div class="card"><div class="card-head"><span class="card-title">' + (state.expenseCat ? esc(state.expenseCat) + ' · 二级分类' : '分类支出占比（可下钻）') + '</span>' +
        (state.expenseCat ? '<div class="chips"><button type="button" class="btn-xs" data-donut-back="1">返回一级</button><button type="button" class="card-link" data-jump-ledger-cat="' + esc(state.expenseCat) + '">看账本 ›</button></div>' : '<span class="badge">点扇区下钻</span>') + '</div>' +
        C.renderDonutChart({ slices: slices, activeKey: state.expenseCat, centerLabel: state.expenseCat || '总支出', privacy: state.privacy }) + '</div>';
  }

  // ---------- 2. 账本（记账[周块→天块] | 投资[股票/基金/虚拟货币/合约]） ----------
  function renderHoldingList(items) {
    if (!items.length) return '<div class="card xs muted">当前分类暂无持仓</div>';
    var head = '<div class="holding-list-head"><span>总市值</span><span>昨日</span><span>今日</span><span>持有</span><span>累计</span></div>';
    var rows = items.map(function (h) {
      var cumPnl = r2(h.holdingPnl + h.realizedPnl + h.dividendTotal);
      var cumPct = h.costCny > 0 ? r2((cumPnl / h.costCny) * 100) : 0;
      function col(v, pct) {
        var cls = v >= 0 ? 'up' : 'down';
        return '<div><div class="h-val mono ' + cls + '">' + C.fmtCompact(v, { signed: true, privacy: state.privacy }) + '</div>' +
          '<div class="h-sub mono ' + cls + '">' + (pct >= 0 ? '+' : '') + pct + '%</div></div>';
      }
      return '<button type="button" class="holding-row" data-open-holding="' + h.id + '">' +
        '<div class="holding-row-top">' +
          '<div style="min-width:0;flex:1">' +
            '<div class="holding-name">' + esc(h.name) + '</div>' +
            '<div class="chips" style="margin-top:3px">' + Det.categoryBadge(h) + '<span class="badge mono">' + h.code + '</span>' + (h.isEstimated ? '<span class="badge badge-warn">估</span>' : '') + '</div>' +
          '</div>' +
          '<span class="muted xs" style="padding-top:2px;flex-shrink:0">›</span>' +
        '</div>' +
        '<div class="holding-row-cols">' +
          '<div><div class="h-val mono">' + C.fmtCompact(h.valueCny, { privacy: state.privacy }) + '</div><div class="h-sub mono">现 ' + h.price + '</div></div>' +
          col(h.yesterdayPnl, h.yesterdayPct) +
          col(h.dayPnl, h.dayPct) +
          col(h.holdingPnl, h.holdingPct) +
          col(cumPnl, cumPct) +
        '</div></button>';
    }).join('');
    return '<div class="holding-list">' + head + rows + '</div>';
  }

  function renderWeeklyGroupedTx(list) {
    if (!list.length) return '<div class="card xs muted">当前日期范围与筛选下无流水</div>';
    var weeks = {};
    list.forEach(function (t) {
      var ws = weekStartOf(t.date);
      if (!weeks[ws]) weeks[ws] = { ws: ws, we: weekEndOf(ws), exp: 0, inc: 0, count: 0, days: {} };
      var w = weeks[ws]; w.count++;
      if (t.type === 'expense') w.exp = r2(w.exp + t.amount);
      if (t.type === 'income') w.inc = r2(w.inc + t.amount);
      if (!w.days[t.date]) w.days[t.date] = { date: t.date, exp: 0, inc: 0, items: [] };
      if (t.type === 'expense') w.days[t.date].exp = r2(w.days[t.date].exp + t.amount);
      if (t.type === 'income') w.days[t.date].inc = r2(w.days[t.date].inc + t.amount);
      w.days[t.date].items.push(t);
    });

    return Object.keys(weeks).sort().reverse().map(function (ws) {
      var w = weeks[ws];
      var collapsed = !!state.collapsedWeeks[ws];
      var daysHtml = Object.keys(w.days).sort().reverse().map(function (ds) {
        var dy = w.days[ds];
        return '<div class="day-block">' +
          '<div class="day-head"><b>' + Number(ds.slice(5, 7)) + '月' + Number(ds.slice(8, 10)) + '日 ' + weekdayLabel(ds) + '</b>' +
            '<span class="mono xs">' + (dy.exp > 0 ? '<span class="muted">支</span> ' + money(dy.exp, { decimals: 0 }) : '') + (dy.inc > 0 ? ' <span class="income">收 +' + money(dy.inc, { decimals: 0 }) + '</span>' : '') + '</span></div>' +
          dy.items.map(function (t) {
            return '<button type="button" class="list-item" data-open-tx="' + t.id + '">' +
              '<div class="list-main"><div class="list-title">' + esc(t.category) + ' · ' + esc(t.sub) + (t.offline ? ' <span class="badge badge-warn">待同步</span>' : '') + '</div>' +
              '<div class="list-sub">' + t.time + ' · ' + esc(t.note || '无备注') + ' · ' + acctName(t.accountId) + '</div></div>' +
              '<div class="list-right mono sm b ' + (t.type === 'income' ? 'income' : t.type === 'transfer' ? 'muted' : '') + '">' + (t.type === 'income' ? '+' : t.type === 'transfer' ? '⇄' : '−') + money(t.amount) + '</div></button>';
          }).join('') + '</div>';
      }).join('');

      return '<div class="week-card">' +
        '<button type="button" class="week-head" data-toggle-week="' + ws + '">' +
          '<div><div class="sm b mono">' + w.ws.slice(5) + ' ~ ' + w.we.slice(5) + '（' + w.count + '笔）</div><div class="xs muted">周总览 · 点此' + (collapsed ? '展开' : '收起') + '</div></div>' +
          '<div style="text-align:right" class="mono xs"><div>支 <b>' + money(w.exp, { decimals: 0 }) + '</b></div>' + (w.inc > 0 ? '<div class="income">收 +' + money(w.inc, { decimals: 0 }) + '</div>' : '<div class="muted">收 ¥0</div>') + '</div>' +
        '</button>' + (collapsed ? '' : '<div class="week-body">' + daysHtml + '</div>') + '</div>';
    }).join('');
  }

  function renderLedger() {
    var topTabs = '<div class="seg"><button type="button" class="' + (state.ledgerSub === 'book' ? 'active' : '') + '" data-ledger-sub="book">记账</button><button type="button" class="' + (state.ledgerSub === 'invest' ? 'active' : '') + '" data-ledger-sub="invest">投资</button></div>';

    if (state.ledgerSub === 'book') {
      var sub = '<div class="row"><div class="chips">' + [['tx', '账单流水'], ['budget', '月度预算'], ['recurring', '周期账单']].map(function (x) {
        return '<button type="button" class="chip' + (state.bookSub === x[0] ? ' active' : '') + '" data-book-sub="' + x[0] + '">' + x[1] + '</button>';
      }).join('') + '</div><button type="button" class="btn-xs" data-action="open-csv">CSV导入</button></div>';

      if (state.bookSub === 'tx') {
        var rng = state.ranges.ledger;
        var list = txInRange(rng.start, rng.end).filter(function (t) { return !state.ledgerFilterCat || t.category === state.ledgerFilterCat; });
        var expSum = r2(list.filter(function (t) { return t.type === 'expense'; }).reduce(function (s, t) { return s + t.amount; }, 0));
        var incSum = r2(list.filter(function (t) { return t.type === 'income'; }).reduce(function (s, t) { return s + t.amount; }, 0));
        var filterChip = state.ledgerFilterCat ? '<div class="chips"><span class="badge badge-primary">已筛选：' + esc(state.ledgerFilterCat) + '</span><button type="button" class="btn-xs" data-action="clear-cat-filter">清除</button></div>' : '';
        return topTabs + sub + renderDateRangeBar('ledger') + filterChip +
          '<div class="grid-3"><div class="kpi-box"><div class="kpi-label">区间支出</div><div class="kpi-val mono">' + C.fmtCompact(expSum, { privacy: state.privacy }) + '</div></div>' +
          '<div class="kpi-box"><div class="kpi-label">区间收入</div><div class="kpi-val mono income">' + C.fmtCompact(incSum, { privacy: state.privacy }) + '</div></div>' +
          '<div class="kpi-box"><div class="kpi-label">结余 / 笔数</div><div class="kpi-val mono">' + C.fmtCompact(incSum - expSum, { privacy: state.privacy }) + '</div><div class="kpi-sub muted">' + list.length + ' 笔</div></div></div>' +
          renderWeeklyGroupedTx(list);
      }
      if (state.bookSub === 'budget') {
        var mTx = txInRange('2026-12-01', D.today);
        var expAll = r2(mTx.filter(function (t) { return t.type === 'expense'; }).reduce(function (s, t) { return s + t.amount; }, 0));
        var totalPct = Math.round((expAll / D.budgets.total) * 100);
        return topTabs + sub + '<div class="card"><div class="row"><span class="card-title">本月总预算</span><span class="mono sm b">' + money(expAll, { decimals: 0 }) + ' / ' + money(D.budgets.total, { decimals: 0 }) + '</span></div>' +
          '<div class="progress" style="margin:8px 0 4px"><span style="width:' + Math.min(100, totalPct) + '%;background:' + (totalPct >= 100 ? 'var(--danger)' : totalPct >= 80 ? 'var(--warning)' : 'var(--primary)') + '"></span></div><div class="xs muted">已用 ' + totalPct + '% · 剩余 ' + money(D.budgets.total - expAll, { decimals: 0 }) + '</div></div>' +
          '<div class="card">' + D.budgets.categories.map(function (b) {
            var used = r2(mTx.filter(function (t) { return t.type === 'expense' && t.category === b.category; }).reduce(function (s, t) { return s + t.amount; }, 0));
            var pct = Math.round((used / b.limit) * 100);
            return '<button type="button" class="list-item" style="display:block" data-jump-ledger-cat="' + esc(b.category) + '"><div class="row"><span class="sm b">' + esc(b.category) + '</span><span class="mono xs">' + money(used, { decimals: 0 }) + ' / ' + money(b.limit, { decimals: 0 }) + ' (' + pct + '%)</span></div>' +
              '<div class="progress" style="margin-top:6px"><span style="width:' + Math.min(100, pct) + '%;background:' + (pct >= 100 ? 'var(--danger)' : pct >= 80 ? 'var(--warning)' : 'var(--primary)') + '"></span></div></button>';
          }).join('') + '</div>';
      }
      return topTabs + sub + '<div class="card"><div class="card-head"><span class="card-title">周期账单</span><span class="xs muted">点击预填记一笔</span></div>' +
        D.recurring.map(function (r) {
          return '<div class="list-item"><div class="list-main"><div class="list-title">' + esc(r.title) + ' <span class="badge">' + r.dueDays + '天后</span></div><div class="list-sub">' + acctName(r.accountId) + (r.toAccountId ? ' → ' + acctName(r.toAccountId) : '') + '</div></div>' +
            '<div class="row-l"><span class="mono sm b">' + money(r.amount, { decimals: 0 }) + '</span><button type="button" class="btn-xs" data-prefill-rec="' + r.id + '">记一笔</button></div></div>';
        }).join('') + '</div>';
    }

    // 账本 -> 投资（股票 / 基金 / 虚拟货币 / 合约 清晰分离）
    var tot = computeTotals();
    var invHeader = '<div class="card"><div class="row"><span class="xs muted">投资总市值（含合约净权益）</span><button type="button" class="btn-xs" data-action="sync-binance">同步币安</button></div>' +
      '<div class="row" style="margin-top:3px"><span class="sm b mono" style="font-size:18px">' + money(tot.invest) + '</span>' +
      '<button type="button" class="xs" data-action="toggle-pnl-split">持有 <b class="mono ' + (tot.holdPnl >= 0 ? 'up' : 'down') + '">' + money(tot.holdPnl, { signed: true, decimals: 0 }) + '</b> ▾</button></div>' +
      (state.showPnlSplit ? '<div class="xs muted mono" style="margin-top:6px;padding-top:6px;border-top:1px solid var(--border)">昨日 ' + money(tot.yestPnl, { signed: true, decimals: 0 }) + ' · 今日 ' + money(tot.dayPnl, { signed: true, decimals: 0 }) + ' · 合约未实现 ' + money(D.futures.unrealizedPnl, { signed: true, decimals: 0 }) + '</div>' : '') + '</div>';

    var invTabs = '<div class="seg">' + [['stock', '股票'], ['fund', '基金'], ['crypto', '虚拟货币'], ['futures', '合约']].map(function (x) {
      return '<button type="button" class="' + (state.investSub === x[0] ? 'active' : '') + '" data-invest-sub="' + x[0] + '">' + x[1] + '</button>';
    }).join('') + '</div>';

    if (state.investSub === 'stock') {
      var stocks = D.holdings.filter(function (h) { return h.category === 'stock' && (state.stockFilter === 'all' || h.market === state.stockFilter); });
      return topTabs + invHeader + invTabs +
        '<div class="chips">' + [['all', '全部股票'], ['a', 'A股'], ['us', '美股']].map(function (m) {
          return '<button type="button" class="chip' + (state.stockFilter === m[0] ? ' active' : '') + '" data-stock-filter="' + m[0] + '">' + m[1] + '</button>';
        }).join('') + '</div>' +
        renderHoldingList(stocks);
    }
    if (state.investSub === 'fund') {
      var funds = D.holdings.filter(function (h) { return h.category === 'fund'; });
      return topTabs + invHeader + invTabs + renderHoldingList(funds);
    }
    if (state.investSub === 'crypto') {
      var cryptos = D.holdings.filter(function (h) { return h.category === 'crypto'; });
      return topTabs + invHeader + invTabs + renderHoldingList(cryptos);
    }
    var f = D.futures;
    var fBody = state.futuresSub === 'pos'
      ? '<div class="card">' + f.positions.map(function (p) {
          return '<button type="button" class="list-item" data-open-future="' + p.id + '"><div class="list-main"><div class="list-title">' + esc(p.symbol) + ' <span class="badge ' + (p.side === '多' ? 'badge-primary' : 'badge-warn') + '">' + p.side + ' ' + p.leverage + '</span></div><div class="list-sub mono">开仓 ' + p.entryPrice + ' · 强平 ' + p.liqPrice + '</div></div>' +
            '<div class="list-right"><div class="mono sm b ' + (p.unrealized >= 0 ? 'up' : 'down') + '">' + money(p.unrealized, { signed: true }) + '</div><div class="xs muted mono">' + p.roe + '</div></div></button>';
        }).join('') + '</div>'
      : state.futuresSub === 'trades'
      ? '<div class="card">' + f.trades.map(function (t) { return '<div class="list-item"><div class="list-main"><div class="list-title">' + t.symbol + ' · ' + t.side + '</div><div class="list-sub mono">' + t.time + ' · 均价 ' + t.price + '</div></div><div class="list-right mono sm">' + (t.pnl ? money(t.pnl, { signed: true }) : '—') + '</div></div>'; }).join('') + '</div>'
      : '<div class="card">' + f.incomes.map(function (t) { return '<div class="list-item"><div class="list-main"><div class="list-title">' + t.symbol + ' · ' + t.type + '</div><div class="list-sub mono">' + t.time + '</div></div><div class="list-right mono sm ' + (t.amount >= 0 ? 'up' : 'down') + '">' + money(t.amount, { signed: true }) + '</div></div>'; }).join('') + '</div>';
    return topTabs + invHeader + invTabs +
      '<div class="kpi-row-4"><div class="kpi-box"><div class="kpi-label">净权益</div><div class="kpi-val mono">' + C.fmtCompact(f.netEquityCny, { privacy: state.privacy }) + '</div></div><div class="kpi-box"><div class="kpi-label">未实现</div><div class="kpi-val mono up">' + C.fmtCompact(f.unrealizedPnl, { signed: true, privacy: state.privacy }) + '</div></div><div class="kpi-box"><div class="kpi-label">当日盈亏</div><div class="kpi-val mono up">' + C.fmtCompact(f.dayPnl, { signed: true, privacy: state.privacy }) + '</div></div><div class="kpi-box"><div class="kpi-label">风险率</div><div class="kpi-val mono income">' + f.uniMMR + '</div></div></div>' +
      '<div class="chips">' + [['pos', '当前持仓'], ['trades', '成交历史'], ['incomes', '资金费率/盈亏']].map(function (x) { return '<button type="button" class="chip' + (state.futuresSub === x[0] ? ' active' : '') + '" data-fut-sub="' + x[0] + '">' + x[1] + '</button>'; }).join('') + '</div>' + fBody;
  }

  // ---------- 3. 账户（点击进完整账户详情二级页） ----------
  function renderAccounts() {
    var tot = computeTotals();
    var list = D.accounts.filter(function (a) { return (state.showArchived || !a.archived) && (state.accountGroup === 'all' || a.group === state.accountGroup); });
    return '<div class="kpi-row-4">' +
      '<div class="kpi-box"><div class="kpi-label">净资产</div><div class="kpi-val mono">' + C.fmtCompact(tot.netWorth, { privacy: state.privacy }) + '</div></div>' +
      '<div class="kpi-box"><div class="kpi-label">可用资金</div><div class="kpi-val mono">' + C.fmtCompact(tot.cash, { privacy: state.privacy }) + '</div></div>' +
      '<div class="kpi-box"><div class="kpi-label">投资市值</div><div class="kpi-val mono">' + C.fmtCompact(tot.invest, { privacy: state.privacy }) + '</div></div>' +
      '<div class="kpi-box"><div class="kpi-label">负债待还</div><div class="kpi-val mono">−' + C.fmtCompact(tot.debt, { privacy: state.privacy }) + '</div></div></div>' +
      '<div class="row wrap"><div class="chips">' + [['all', '全部'], ['cash', '日常资金'], ['invest', '投资账户'], ['credit', '信用卡']].map(function (g) {
        return '<button type="button" class="chip' + (state.accountGroup === g[0] ? ' active' : '') + '" data-acct-group="' + g[0] + '">' + g[1] + '</button>';
      }).join('') + '</div><button type="button" class="chip' + (state.showArchived ? ' active' : '') + '" data-action="toggle-archived">已归档</button></div>' +
      '<div class="xs muted">点击任意账户查看：日期范围 + 日历统计 + 余额曲线 + 账户流水</div>' +
      '<div class="stack">' + list.map(function (a) {
        var usedPct = a.creditLimit ? Math.round((Math.abs(a.balance) / a.creditLimit) * 100) : 0;
        return '<div class="card card-click" data-open-account="' + a.id + '">' +
          '<div class="row"><div class="row-l"><b class="sm">' + esc(a.name) + '</b><span class="badge">' + (a.archived ? '已归档' : a.note) + '</span>' + (a.group === 'credit' ? '<span class="badge badge-warn">待还</span>' : '') + '</div>' +
          '<span class="mono sm b">' + (a.balance < 0 ? '−' + money(Math.abs(a.balance)) : money(a.balance)) + ' ›</span></div>' +
          (a.creditLimit ? '<div class="progress" style="margin-top:8px"><span style="width:' + usedPct + '%;background:var(--warning)"></span></div><div class="xs muted mono" style="margin-top:3px">额度已用 ' + usedPct + '% · 剩 ' + a.dueDays + ' 天还款</div>' : '') +
          '<div class="chips" style="margin-top:8px">' +
            (a.group === 'credit' ? '<button type="button" class="btn-xs" data-repay-acct="' + a.id + '">一键还款</button>' : '') +
            '<button type="button" class="btn-xs" data-entry-acct="' + a.id + '">记一笔</button>' +
          '</div></div>';
      }).join('') + '</div>';
  }

  // ---------- 4. 设置与二级配置页 ----------
  function renderSettings() {
    return '<div class="card"><div class="card-head"><span class="card-title">核心配置</span></div>' +
      '<button type="button" class="list-item" data-open-sec="theme"><div class="list-main"><div class="list-title">外观与材质</div><div class="list-sub">亮/暗模式 · 涨跌色 · 隐私隐藏</div></div><span class="muted">›</span></button>' +
      '<button type="button" class="list-item" data-open-sec="auto"><div class="list-main"><div class="list-title">自动记账中心（Android）</div><div class="list-sub">无障碍 + 通知栏双通道 · 悬浮窗 1 秒确认</div></div><span class="muted">›</span></button>' +
      '<button type="button" class="list-item" data-open-sec="exchange"><div class="list-main"><div class="list-title">交易所同步（币安）</div><div class="list-sub">只读 API · 统一账户 + 合约历史</div></div><span class="muted">›</span></button></div>' +
      '<div class="card"><div class="card-head"><span class="card-title">安全与离线待发</span></div>' +
        '<div class="switch-row"><div><div class="sm b">指纹 / 面容解锁</div><div class="xs muted">重开应用时校验本地生物识别</div></div><button type="button" class="chip' + (state.biometricOn ? ' active' : '') + '" data-action="toggle-bio">' + (state.biometricOn ? '已开' : '已关') + '</button></div>' +
        '<div class="switch-row"><div><div class="sm b">登录 / 锁屏预览</div><div class="xs muted">不含服务器地址输入框</div></div><button type="button" class="btn-xs" data-open-sec="lock">预览</button></div>' +
        '<div class="switch-row"><div><div class="sm b">离线待发账单：' + state.outbox.length + ' 笔</div><div class="xs muted">断网入账先存本地防丢单</div></div><button type="button" class="btn-xs" data-action="flush-outbox">立即补发</button></div></div>';
  }

  function renderSecPage() {
    if (state.secPage === 'holding') return Det.renderHoldingDetail({ state: state, money: money });
    if (state.secPage === 'account') return Det.renderAccountDetail({ state: state, money: money, renderDateRangeBar: renderDateRangeBar });
    if (state.secPage === 'theme') {
      return '<div class="card"><div class="switch-row"><span class="sm b">明暗模式</span><div class="seg" style="width:130px"><button type="button" class="' + (state.theme === 'light' ? 'active' : '') + '" data-set-theme="light">亮色</button><button type="button" class="' + (state.theme === 'dark' ? 'active' : '') + '" data-set-theme="dark">暗色</button></div></div>' +
        '<div class="switch-row"><span class="sm b">涨跌色语义</span><div class="seg" style="width:150px"><button type="button" class="' + (state.pnlScheme === 'cn' ? 'active' : '') + '" data-set-pnl="cn">红涨绿跌</button><button type="button" class="' + (state.pnlScheme === 'global' ? 'active' : '') + '" data-set-pnl="global">绿涨红跌</button></div></div>' +
        '<div class="switch-row"><span class="sm b">隐私隐藏（****）</span><button type="button" class="chip' + (state.privacy ? ' active' : '') + '" data-action="toggle-privacy">' + (state.privacy ? '已隐藏' : '明文') + '</button></div></div>';
    }
    if (state.secPage === 'auto') {
      return '<div class="card"><div class="row"><span class="card-title">权限体检</span><span class="badge badge-primary">模拟已授权</span></div><div class="xs muted" style="margin:6px 0">无障碍服务 ✓ · 通知栏监听 ✓ · 悬浮窗 ✓</div><button type="button" class="btn-primary" style="width:100%" data-action="sim-float">模拟微信支付 ¥38.50 悬浮窗确认</button></div>' +
        '<div class="card">' + D.autoRules.map(function (r) {
          return '<div class="switch-row"><div><div class="sm b">' + r.name + '</div><div class="xs muted">' + r.channel + ' · ' + r.mode + '</div></div><button type="button" class="chip' + (r.enabled ? ' active' : '') + '" data-toggle-rule="' + r.id + '">' + (r.enabled ? '启用' : '关闭') + '</button></div>';
        }).join('') + '</div>';
    }
    if (state.secPage === 'exchange') {
      return '<div class="card"><div class="row"><div><div class="sm b">币安统一账户（只读）</div><div class="xs muted">Key: bn_****_9a2f</div></div><span class="badge badge-primary">正常</span></div>' +
        '<div class="row" style="margin-top:10px"><button type="button" class="btn-primary" style="flex:1" data-action="sync-binance">立即同步</button><button type="button" class="btn-outline" style="flex:1" data-action="go-futures">查看合约 ›</button></div></div>';
    }
    return '<div class="full-lock"><div class="card" style="text-align:center"><div style="font-size:20px;font-weight:800">OneLedger</div><div class="xs muted" style="margin:6px 0 12px">已启用指纹解锁（不暴露服务器地址）</div><button type="button" class="btn-primary" style="width:100%" data-action="close-sec">模拟指纹通过，进入首页</button></div></div>';
  }

  function renderHeader() {
    var h = getHeaderTitle();
    document.getElementById('app-header').innerHTML =
      '<div class="header-left">' + (h.back ? '<button type="button" class="icon-btn" data-action="close-sec" aria-label="返回">←</button>' : '') +
      '<span class="header-title">' + esc(h.title) + '</span>' + (h.badge ? '<span class="header-badge">' + h.badge + '</span>' : '') + '</div>' +
      '<div class="header-actions"><button type="button" class="icon-btn' + (state.privacy ? ' active' : '') + '" data-action="toggle-privacy">' + (state.privacy ? '显' : '隐') + '</button></div>';
  }

  function renderOutboxBanner() {
    var el = document.getElementById('outbox-banner');
    if (!state.outbox.length) { el.hidden = true; return; }
    el.hidden = false;
    el.innerHTML = '<span>离线待发 ' + state.outbox.length + ' 笔账单</span><button type="button" class="btn-xs" data-action="flush-outbox">立即补发</button>';
  }

  function renderDock() {
    var el = document.getElementById('bottom-dock');
    var items = [{ id: 'overview', icon: '◔', label: '总览' }, { id: 'ledger', icon: '▤', label: '账本' }, { id: 'entry', center: true }, { id: 'accounts', icon: '▣', label: '账户' }, { id: 'settings', icon: '⚙', label: '设置' }];
    el.innerHTML = items.map(function (it) {
      if (it.center) return '<div class="dock-center-wrap"><button type="button" class="dock-plus" id="dock-plus-btn" aria-label="记账（长按进自动记账）">+</button><span class="dock-plus-label">记账</span></div>';
      var active = !state.secPage && state.tab === it.id;
      return '<button type="button" class="dock-btn' + (active ? ' active' : '') + '" data-nav-tab="' + it.id + '"><span class="dock-icon">' + it.icon + '</span><span>' + it.label + '</span></button>';
    }).join('');
    var btn = document.getElementById('dock-plus-btn');
    if (!btn) return;
    var timer = null, fired = false;
    btn.addEventListener('pointerdown', function () {
      fired = false;
      timer = setTimeout(function () { fired = true; state.secPage = 'auto'; toast('长按已进入自动记账中心'); render(); }, 450);
    });
    function cancel() { if (timer) { clearTimeout(timer); timer = null; } }
    btn.addEventListener('pointerup', function () { cancel(); if (!fired) openEntrySheet({ date: state.selectedDate }); });
    btn.addEventListener('pointerleave', cancel);
  }

  function openEntrySheet(draft) {
    state.entryDraft = Object.assign({ type: 'expense', amount: '', accountId: 'cmb_credit', toAccountId: 'cmb_debit', category: '餐饮', sub: '晚餐', date: D.today, note: '' }, draft || {});
    state.overlay = { type: 'entry' }; renderOverlay();
  }

  function renderOverlay() {
    var layer = document.getElementById('overlay-layer');
    var ov = state.overlay;
    if (!ov) { layer.hidden = true; layer.innerHTML = ''; layer.className = 'overlay-layer'; return; }
    layer.hidden = false;
    layer.className = 'overlay-layer' + (ov.type === 'float' ? ' top-banner' : '');

    if (ov.type === 'entry') {
      var dr = state.entryDraft;
      var cats = Object.keys(D.categories).filter(function (k) { return dr.type === 'income' ? k === '收入' : k !== '收入'; });
      if (cats.indexOf(dr.category) < 0) { dr.category = cats[0]; dr.sub = D.categories[dr.category][0]; }
      var subs = D.categories[dr.category] || [];
      layer.innerHTML = '<div class="sheet">' +
        '<div class="row"><span class="card-title">记一笔</span><div class="chips"><button type="button" class="chip" data-action="go-auto-from-sheet">⚡ 自动记账</button><button type="button" class="btn-xs" data-action="close-overlay">关闭</button></div></div>' +
        '<div class="seg">' + [['expense', '支出'], ['income', '收入'], ['transfer', '转账']].map(function (t) { return '<button type="button" class="' + (dr.type === t[0] ? 'active' : '') + '" data-entry-type="' + t[0] + '">' + t[1] + '</button>'; }).join('') + '</div>' +
        '<div class="kpi-box" style="text-align:right;padding:8px 12px"><div class="kpi-label">金额 (CNY)' + (state.offline ? ' · 离线将暂存' : '') + '</div><div class="mono" style="font-size:22px;font-weight:800">' + (dr.amount || '0') + '</div></div>' +
        '<div class="grid-2">' +
          '<div class="field"><label>' + (dr.type === 'transfer' ? '转出账户' : '账户') + '</label><select class="select" id="entry-acct">' + D.accounts.filter(function (a) { return !a.archived; }).map(function (a) { return '<option value="' + a.id + '"' + (dr.accountId === a.id ? ' selected' : '') + '>' + a.name + '</option>'; }).join('') + '</select></div>' +
          (dr.type === 'transfer'
            ? '<div class="field"><label>转入账户</label><select class="select" id="entry-to">' + D.accounts.filter(function (a) { return !a.archived; }).map(function (a) { return '<option value="' + a.id + '"' + (dr.toAccountId === a.id ? ' selected' : '') + '>' + a.name + '</option>'; }).join('') + '</select></div>'
            : '<div class="field"><label>一级分类</label><select class="select" id="entry-cat">' + cats.map(function (c) { return '<option value="' + c + '"' + (dr.category === c ? ' selected' : '') + '>' + c + '</option>'; }).join('') + '</select></div>') +
        '</div>' +
        '<div class="grid-2">' +
          (dr.type === 'transfer' ? '<div class="field"><label>日期</label><input class="input" type="date" id="entry-date" value="' + dr.date + '"/></div>' : '<div class="field"><label>二级分类</label><select class="select" id="entry-sub">' + subs.map(function (s) { return '<option value="' + s + '"' + (dr.sub === s ? ' selected' : '') + '>' + s + '</option>'; }).join('') + '</select></div>') +
          '<div class="field"><label>备注</label><input class="input" id="entry-note" value="' + esc(dr.note) + '"/></div>' +
        '</div>' +
        '<div class="keypad">' + ['7', '8', '9', '⌫', '4', '5', '6', 'C', '1', '2', '3', '.', '0', '00', '保存'].map(function (k) {
          return '<button type="button" class="' + (k === '保存' ? 'submit-key' : '') + '" style="' + (k === '保存' ? 'grid-column:span 2' : '') + '" data-key="' + k + '">' + k + '</button>';
        }).join('') + '</div></div>';
      return;
    }

    if (ov.type === 'trade') {
      var td = state.tradeDraft;
      var th = D.holdings.find(function (x) { return x.id === td.holdingId; });
      layer.innerHTML = '<div class="sheet">' +
        '<div class="row"><span class="card-title">' + td.type + ' · ' + esc(th.name) + '</span><button type="button" class="btn-xs" data-action="close-overlay">关闭</button></div>' +
        '<div class="seg">' + ['买入', '卖出', '分红'].map(function (x) { return '<button type="button" class="' + (td.type === x ? 'active' : '') + '" data-switch-trade="' + x + '">' + x + '</button>'; }).join('') + '</div>' +
        '<div class="grid-2">' +
          (td.type === '分红' ? '<div class="field"><label>分红金额 (CNY)</label><input class="input" id="td-amount" value="' + td.amount + '"/></div>'
            : '<div class="field"><label>数量（份/股）</label><input class="input" id="td-qty" value="' + td.qty + '"/></div><div class="field"><label>成交单价 (' + th.currency + ')</label><input class="input" id="td-price" value="' + td.price + '"/></div>') +
        '</div>' +
        '<div class="grid-2"><div class="field"><label>日期</label><input class="input" type="date" id="td-date" value="' + td.date + '"/></div><div class="field"><label>手续费 (CNY)</label><input class="input" id="td-fee" value="' + td.fee + '"/></div></div>' +
        '<div class="field"><label>备注</label><input class="input" id="td-note" value="' + esc(td.note) + '"/></div>' +
        '<button type="button" class="btn-primary" data-action="submit-trade">确认' + td.type + '并写入流水</button></div>';
      return;
    }

    if (ov.type === 'future') {
      var fp = D.futures.positions.find(function (x) { return x.id === ov.id; });
      layer.innerHTML = '<div class="sheet"><div class="row"><span class="card-title">' + fp.symbol + ' ' + fp.side + ' ' + fp.leverage + '</span><button type="button" class="btn-xs" data-action="close-overlay">关闭</button></div>' +
        '<div class="kpi-row-4"><div class="kpi-box"><div class="kpi-label">未实现</div><div class="kpi-val mono ' + (fp.unrealized >= 0 ? 'up' : 'down') + '">' + money(fp.unrealized, { signed: true, decimals: 0 }) + '</div></div><div class="kpi-box"><div class="kpi-label">ROE</div><div class="kpi-val mono">' + fp.roe + '</div></div><div class="kpi-box"><div class="kpi-label">保证金</div><div class="kpi-val mono">' + fp.margin + '</div></div><div class="kpi-box"><div class="kpi-label">强平价</div><div class="kpi-val mono warn">' + fp.liqPrice + '</div></div></div>' +
        '<div class="card xs mono">开仓均价：' + fp.entryPrice + ' · 盈亏平衡：' + fp.breakEven + '<br/>维持保证金：' + fp.maintMargin + ' · 挂单名义：' + fp.openOrderNotional + '</div></div>';
      return;
    }

    if (ov.type === 'tx') {
      var t = D.transactions.find(function (x) { return x.id === ov.id; });
      if (!t) return;
      layer.innerHTML = '<div class="sheet"><div class="row"><span class="card-title">交易详情</span><button type="button" class="btn-xs" data-action="close-overlay">关闭</button></div>' +
        '<div class="kpi-box"><div class="kpi-label">' + esc(t.category) + ' · ' + esc(t.sub) + '</div><div class="hero-val mono" style="font-size:22px">' + (t.type === 'income' ? '+' : '−') + money(t.amount) + '</div><div class="xs muted">' + t.date + ' ' + t.time + ' · ' + acctName(t.accountId) + ' · ' + esc(t.note) + '</div></div>' +
        '<div class="row"><button type="button" class="btn-outline danger" style="flex:1" data-del-tx="' + t.id + '">删除并回滚余额</button><button type="button" class="btn-primary" style="flex:1" data-action="close-overlay">确定</button></div></div>';
      return;
    }

    if (ov.type === 'csv') {
      layer.innerHTML = '<div class="sheet"><div class="row"><span class="card-title">账单 CSV 导入（模拟预览）</span><button type="button" class="btn-xs" data-action="close-overlay">关闭</button></div>' +
        '<div class="card xs">1. 12-24 麦当劳 ¥42.00（新增）<br/>2. 12-23 滴滴打车 ¥62.00（重复已跳过）<br/>3. 12-20 盒马鲜生 ¥128.50（新增）</div>' +
        '<button type="button" class="btn-primary" data-action="confirm-csv">导入新增的 2 笔</button></div>';
      return;
    }

    if (ov.type === 'qdii') {
      layer.innerHTML = '<div class="sheet"><div class="row"><span class="card-title">QDII 估值配置（模拟）</span><button type="button" class="btn-xs" data-action="close-overlay">关闭</button></div>' +
        '<div class="card xs">当前层级：Tier 2 重仓穿透（QQQ 92% 权重）<br/>基准官方净值日：2026-12-24<br/>可配置映射指数或手动校正权重。</div>' +
        '<button type="button" class="btn-primary" data-action="close-overlay">保存配置（模拟）</button></div>';
      return;
    }

    if (ov.type === 'float') {
      layer.innerHTML = '<div class="float-card"><div class="row"><span class="sm b">⚡ 自动记账识别 · 微信支付</span><span class="badge badge-primary">悬浮窗</span></div>' +
        '<div class="xs muted" style="margin:4px 0 8px">支出 <b>¥38.50</b> · 瑞幸咖啡 · 餐饮/咖啡奶茶</div>' +
        '<div class="row"><button type="button" class="btn-primary" style="flex:1;height:28px" data-action="accept-float">1秒入账</button><button type="button" class="btn-outline" style="height:28px" data-action="edit-float">修改</button><button type="button" class="btn-xs" data-action="close-overlay">忽略</button></div></div>';
    }
  }

  function renderInspector() {
    var h = getHeaderTitle();
    var navs = [
      { label: '首页', act: 'jump:overview:home', active: state.tab === 'overview' && state.overviewSub === 'home' && !state.secPage },
      { label: '资产总览', act: 'jump:overview:asset', active: state.tab === 'overview' && state.overviewSub === 'asset' && !state.secPage },
      { label: '投资统计', act: 'jump:overview:invest', active: state.tab === 'overview' && state.overviewSub === 'invest' && !state.secPage },
      { label: '收支统计', act: 'jump:overview:expense', active: state.tab === 'overview' && state.overviewSub === 'expense' && !state.secPage },
      { label: '消费账本', act: 'jump:ledger:book', active: state.tab === 'ledger' && state.ledgerSub === 'book' && !state.secPage },
      { label: '股票持仓', act: 'jump:ledger:stock', active: state.tab === 'ledger' && state.ledgerSub === 'invest' && state.investSub === 'stock' && !state.secPage },
      { label: '基金持仓', act: 'jump:ledger:fund', active: state.tab === 'ledger' && state.ledgerSub === 'invest' && state.investSub === 'fund' && !state.secPage },
      { label: '持仓详情(长名基金)', act: 'open:holding:h_nasdaq', active: state.secPage === 'holding' },
      { label: '账户资产', act: 'jump:accounts', active: state.tab === 'accounts' && !state.secPage },
      { label: '账户详情(招行卡)', act: 'open:account:cmb_debit', active: state.secPage === 'account' },
      { label: '系统设置', act: 'jump:settings', active: state.tab === 'settings' && !state.secPage },
      { label: '自动记账', act: 'sec:auto', active: state.secPage === 'auto' }
    ];
    document.getElementById('inspector-body').innerHTML =
      '<div class="insp-sec"><div class="insp-label">当前状态</div><div class="kpi-box"><div class="kpi-label">左上角标题</div><div class="kpi-val">' + esc(h.title) + '</div><div class="xs muted">选中日：' + state.selectedDate + '</div></div></div>' +
      '<div class="insp-sec"><div class="insp-label">快捷开关</div><div class="chips">' +
        '<button type="button" class="chip' + (state.theme === 'dark' ? ' active' : '') + '" data-action="toggle-theme">' + (state.theme === 'dark' ? '暗色中' : '亮色中') + '</button>' +
        '<button type="button" class="chip' + (state.privacy ? ' active' : '') + '" data-action="toggle-privacy">隐私****</button>' +
        '<button type="button" class="chip' + (state.pnlScheme === 'global' ? ' active' : '') + '" data-action="toggle-pnl">' + (state.pnlScheme === 'cn' ? '红涨绿跌' : '绿涨红跌') + '</button>' +
        '<button type="button" class="chip' + (state.offline ? ' active' : '') + '" data-action="toggle-offline">' + (state.offline ? '模拟离线' : '在线') + '</button>' +
      '</div></div>' +
      '<div class="insp-sec"><div class="insp-label">全部页面一键跳转</div><div class="route-grid">' + navs.map(function (n) { return '<button type="button" class="route-btn' + (n.active ? ' active' : '') + '" data-insp-go="' + n.act + '">' + n.label + '</button>'; }).join('') + '</div></div>' +
      '<div class="insp-sec"><div class="insp-label">本次 V2 新增重点</div><div class="xs muted" style="line-height:1.6">1. 首页底部加入近期流水。<br/>2. 总览/投资/收支/账本/账户详情均有日期范围选择（默认本月）。<br/>3. 日历补全完整周（周一~周日），点上月灰格自动跳到上月日历。<br/>4. 投资与收支曲线去掉柱状图；文案人话化为「持仓盈亏排行」。<br/>5. 账本流水按周块→天块展示（含周/日总览）。<br/>6. 股票/基金/虚拟货币/合约分离，持仓名称分行+6项指标，详情参照 Web 含买入/卖出/流水。<br/>7. 账户详情含范围选择+日历+曲线+流水。</div></div>';
  }

  function render() {
    document.documentElement.setAttribute('data-theme', state.theme);
    document.documentElement.setAttribute('data-pnl', state.pnlScheme);
    renderHeader(); renderOutboxBanner(); renderDock();
    var content = document.getElementById('page-content');
    if (state.secPage) content.innerHTML = renderSecPage();
    else if (state.tab === 'overview') {
      content.innerHTML = renderOverviewTabs() +
        (state.overviewSub === 'home' ? renderHome() : state.overviewSub === 'asset' ? renderAssetOverview() : state.overviewSub === 'invest' ? renderInvestStats() : renderExpenseStats());
    } else if (state.tab === 'ledger') content.innerHTML = renderLedger();
    else if (state.tab === 'accounts') content.innerHTML = renderAccounts();
    else content.innerHTML = renderSettings();
    renderOverlay(); renderInspector();
  }

  function commitTransaction(tx) {
    var id = 't_' + Date.now();
    var rec = Object.assign({ id: id, time: '20:40', offline: state.offline }, tx);
    D.transactions.unshift(rec);
    var src = D.accounts.find(function (a) { return a.id === rec.accountId; });
    if (src) src.balance = rec.type === 'income' ? r2(src.balance + rec.amount) : r2(src.balance - rec.amount);
    if (rec.type === 'transfer') {
      var dst = D.accounts.find(function (a) { return a.id === rec.toAccountId; });
      if (dst) dst.balance = r2(dst.balance + rec.amount);
    }
    var snap = D.snapshots[rec.date];
    if (snap) {
      if (rec.type === 'expense') { snap.expense = r2(snap.expense + rec.amount); snap.cash = r2(snap.cash - rec.amount); }
      if (rec.type === 'income') { snap.income = r2(snap.income + rec.amount); snap.cash = r2(snap.cash + rec.amount); }
      snap.netWorth = r2(snap.cash + snap.invest - snap.debt);
    }
    if (state.offline) { state.outbox.push(id); toast('已离线暂存待发队列'); }
    else toast('已入账，余额与统计已同步');
  }

  function handleCalendarPick(dateStr, scope, isOtherMonth) {
    state.selectedDate = dateStr;
    if (isOtherMonth) {
      var targetYm = ymOf(dateStr);
      if (scope === 'holding_detail') {
        state.holdingCalMonth = targetYm;
      } else if (state.ranges[scope]) {
        var rng = state.ranges[scope];
        rng.calMonth = targetYm;
        rng.start = targetYm + '-01';
        rng.end = lastDayOfMonth(targetYm);
        rng.preset = targetYm === '2026-12' ? 'this_month' : targetYm === '2026-11' ? 'last_month' : 'custom';
      }
      toast('已切换至 ' + targetYm.replace('-', '年') + '月');
    }
    render();
  }

  document.addEventListener('click', function (e) {
    var t = e.target.closest('button, [data-pick-date], [data-donut-key], [data-open-account], [data-action="go-asset-curve"]');
    if (!t) {
      if (e.target.id === 'overlay-layer' && state.overlay && state.overlay.type !== 'float') { state.overlay = null; renderOverlay(); }
      return;
    }
    if (t.id === 'toggle-inspector') { document.getElementById('inspector').hidden = true; document.getElementById('open-inspector').hidden = false; return; }
    if (t.id === 'open-inspector') { document.getElementById('inspector').hidden = false; document.getElementById('open-inspector').hidden = true; return; }

    var ds = t.dataset;
    if (ds.navTab) { state.secPage = null; state.tab = ds.navTab; render(); return; }
    if (ds.ovSub) { state.secPage = null; state.tab = 'overview'; state.overviewSub = ds.ovSub; render(); return; }
    if (ds.rangePreset) { applyPreset(ds.rangeScope, ds.rangePreset); render(); return; }
    if (ds.applyRange) {
      var sc = ds.applyRange;
      var sVal = document.getElementById('rc-start-' + sc).value;
      var eVal = document.getElementById('rc-end-' + sc).value;
      if (sVal && eVal && sVal <= eVal) {
        state.ranges[sc].start = sVal; state.ranges[sc].end = eVal; state.ranges[sc].calMonth = ymOf(eVal);
        state.ranges[sc].customOpen = false; state.selectedDate = eVal; render();
      } else toast('请检查起止日期');
      return;
    }
    if (ds.calShift) {
      var shift = Number(ds.calShift), cScope = ds.calScope;
      if (cScope === 'holding_detail') state.holdingCalMonth = shiftYm(state.holdingCalMonth, shift);
      else {
        var nextYm = shiftYm(state.ranges[cScope].calMonth, shift);
        state.ranges[cScope].calMonth = nextYm;
        state.ranges[cScope].start = nextYm + '-01';
        state.ranges[cScope].end = lastDayOfMonth(nextYm);
        state.ranges[cScope].preset = nextYm === '2026-12' ? 'this_month' : nextYm === '2026-11' ? 'last_month' : 'custom';
        state.selectedDate = state.ranges[cScope].end;
      }
      render(); return;
    }
    if (ds.pickDate) { handleCalendarPick(ds.pickDate, ds.pickScope, ds.otherMonth === '1'); return; }
    if (ds.assetView) { state.assetView = ds.assetView; render(); return; }
    if (ds.assetMetric) { state.assetMetric = ds.assetMetric; render(); return; }
    if (ds.invView) { state.investView = ds.invView; render(); return; }
    if (ds.invMkt) { state.investMarket = ds.invMkt; render(); return; }
    if (ds.expView) { state.expenseView = ds.expView; render(); return; }
    if (ds.expMode) { state.expenseMode = ds.expMode; render(); return; }
    if (ds.ledgerSub) { state.ledgerSub = ds.ledgerSub; render(); return; }
    if (ds.bookSub) { state.bookSub = ds.bookSub; render(); return; }
    if (ds.investSub) { state.investSub = ds.investSub; render(); return; }
    if (ds.stockFilter) { state.stockFilter = ds.stockFilter; render(); return; }
    if (ds.futSub) { state.futuresSub = ds.futSub; render(); return; }
    if (ds.acctGroup) { state.accountGroup = ds.acctGroup; render(); return; }
    if (ds.acctDview) { state.acctDetailView = ds.acctDview; render(); return; }
    if (ds.toggleWeek) { state.collapsedWeeks[ds.toggleWeek] = !state.collapsedWeeks[ds.toggleWeek]; render(); return; }
    if (ds.openSec) { state.secPage = ds.openSec; render(); return; }
    if (ds.setTheme) { state.theme = ds.setTheme; render(); return; }
    if (ds.setPnl) { state.pnlScheme = ds.setPnl; render(); return; }
    if (ds.donutKey) { if (!state.expenseCat) { state.expenseCat = ds.donutKey; render(); } return; }
    if (ds.donutBack) { state.expenseCat = ''; render(); return; }

    if (ds.jumpInvestDay) { state.selectedDate = ds.jumpInvestDay; state.ranges.invest.calMonth = ymOf(ds.jumpInvestDay); state.overviewSub = 'invest'; state.investView = 'calendar'; render(); return; }
    if (ds.jumpExpDay) { state.selectedDate = ds.jumpExpDay; state.ranges.expense.calMonth = ymOf(ds.jumpExpDay); state.overviewSub = 'expense'; state.expenseView = 'calendar'; render(); return; }
    if (ds.jumpLedgerCat) { state.secPage = null; state.tab = 'ledger'; state.ledgerSub = 'book'; state.bookSub = 'tx'; state.ledgerFilterCat = ds.jumpLedgerCat; render(); return; }
    if (ds.allocGo) {
      state.secPage = null;
      if (ds.allocGo === 'accounts') state.tab = 'accounts';
      else { state.tab = 'ledger'; state.ledgerSub = 'invest'; state.investSub = ds.allocGo; }
      render(); return;
    }
    if (ds.openHolding) { state.prevTab = state.tab; state.secPage = 'holding'; state.detailId = ds.openHolding; state.holdingCalMonth = '2026-12'; state.overlay = null; render(); return; }
    if (ds.openAccount) { state.prevTab = 'accounts'; state.secPage = 'account'; state.detailId = ds.openAccount; state.acctFilterByDay = false; state.overlay = null; render(); return; }
    if (ds.openFuture) { state.overlay = { type: 'future', id: ds.openFuture }; renderOverlay(); return; }
    if (ds.openTx) { state.overlay = { type: 'tx', id: ds.openTx }; renderOverlay(); return; }
    if (ds.addOnDate) { openEntrySheet({ date: ds.addOnDate }); return; }
    if (ds.entryAcct) { openEntrySheet({ accountId: ds.entryAcct }); return; }
    if (ds.transferAcct) { openEntrySheet({ type: 'transfer', accountId: ds.transferAcct, toAccountId: 'alipay' }); return; }
    if (ds.repayAcct) {
      var ca = D.accounts.find(function (x) { return x.id === ds.repayAcct; });
      openEntrySheet({ type: 'transfer', amount: ca ? String(Math.abs(ca.balance)) : '', accountId: 'cmb_debit', toAccountId: ds.repayAcct, note: '信用卡还款' }); return;
    }
    if (ds.prefillRec) {
      var r = D.recurring.find(function (x) { return x.id === ds.prefillRec; });
      if (r) openEntrySheet({ type: r.type, amount: String(r.amount), accountId: r.accountId, toAccountId: r.toAccountId || 'cmb_credit', category: r.category, sub: r.sub, note: r.title }); return;
    }
    if (ds.tradeHid) {
      var th = D.holdings.find(function (x) { return x.id === ds.tradeHid; });
      state.tradeDraft = { holdingId: th.id, type: ds.tradeType, qty: th.category === 'fund' ? '100' : '1', price: String(th.price), amount: '200', fee: '2.00', date: D.today, note: '' };
      state.overlay = { type: 'trade' }; renderOverlay(); return;
    }
    if (ds.switchTrade) { state.tradeDraft.type = ds.switchTrade; renderOverlay(); return; }
    if (ds.delItx) {
      var ii = D.investTxs.findIndex(function (x) { return x.id === ds.delItx; });
      if (ii >= 0) { D.investTxs.splice(ii, 1); toast('已删除该笔持仓流水（模拟）'); render(); } return;
    }
    if (ds.delTx) {
      var idx = D.transactions.findIndex(function (x) { return x.id === ds.delTx; });
      if (idx >= 0) {
        var rem = D.transactions.splice(idx, 1)[0];
        var acc = D.accounts.find(function (a) { return a.id === rem.accountId; });
        if (acc) acc.balance = rem.type === 'income' ? r2(acc.balance - rem.amount) : r2(acc.balance + rem.amount);
        state.overlay = null; toast('已删除并回滚余额'); render();
      } return;
    }
    if (ds.toggleRule) { var ar = D.autoRules.find(function (x) { return x.id === ds.toggleRule; }); if (ar) { ar.enabled = !ar.enabled; render(); } return; }
    if (ds.entryType) { state.entryDraft.type = ds.entryType; renderOverlay(); return; }
    if (ds.key) {
      var dr = state.entryDraft;
      if (ds.key === '⌫') dr.amount = dr.amount.slice(0, -1);
      else if (ds.key === 'C') dr.amount = '';
      else if (ds.key === '保存') {
        var amt = parseFloat(dr.amount); if (!amt || amt <= 0) { toast('请输入大于 0 的金额'); return; }
        commitTransaction({ date: dr.date, type: dr.type, amount: r2(amt), accountId: dr.accountId, toAccountId: dr.toAccountId, category: dr.category, sub: dr.sub, note: dr.note || dr.sub });
        state.overlay = null; render(); return;
      } else { if (ds.key === '.' && dr.amount.indexOf('.') >= 0) return; if (dr.amount.length < 9) dr.amount += ds.key; }
      renderOverlay(); return;
    }
    if (ds.inspGo) {
      var p = ds.inspGo.split(':'); state.overlay = null;
      if (p[0] === 'sec') state.secPage = p[1];
      else if (p[0] === 'open') { state.secPage = p[1]; state.detailId = p[2]; state.holdingCalMonth = '2026-12'; }
      else {
        state.secPage = null; state.tab = p[1];
        if (p[1] === 'overview') state.overviewSub = p[2];
        if (p[1] === 'ledger') {
          if (p[2] === 'book') { state.ledgerSub = 'book'; state.bookSub = 'tx'; }
          else { state.ledgerSub = 'invest'; state.investSub = p[2]; }
        }
      }
      render(); return;
    }

    switch (ds.action) {
      case 'close-sec': state.secPage = null; render(); break;
      case 'close-overlay': state.overlay = null; renderOverlay(); break;
      case 'toggle-privacy': state.privacy = !state.privacy; render(); break;
      case 'toggle-theme': state.theme = state.theme === 'light' ? 'dark' : 'light'; render(); break;
      case 'toggle-pnl': state.pnlScheme = state.pnlScheme === 'cn' ? 'global' : 'cn'; render(); break;
      case 'toggle-offline': state.offline = !state.offline; toast(state.offline ? '已切到模拟离线' : '已恢复在线'); render(); break;
      case 'toggle-bio': state.biometricOn = !state.biometricOn; render(); break;
      case 'toggle-archived': state.showArchived = !state.showArchived; render(); break;
      case 'toggle-pnl-split': state.showPnlSplit = !state.showPnlSplit; render(); break;
      case 'toggle-acct-day-filter': state.acctFilterByDay = !state.acctFilterByDay; render(); break;
      case 'clear-cat-filter': state.ledgerFilterCat = ''; render(); break;
      case 'go-asset-curve': state.overviewSub = 'asset'; state.assetView = 'curve'; render(); break;
      case 'go-book-tx': state.secPage = null; state.tab = 'ledger'; state.ledgerSub = 'book'; state.bookSub = 'tx'; render(); break;
      case 'go-budget': state.tab = 'ledger'; state.ledgerSub = 'book'; state.bookSub = 'budget'; render(); break;
      case 'go-recurring': state.tab = 'ledger'; state.ledgerSub = 'book'; state.bookSub = 'recurring'; render(); break;
      case 'go-stocks': state.secPage = null; state.tab = 'ledger'; state.ledgerSub = 'invest'; state.investSub = 'stock'; render(); break;
      case 'go-funds': state.secPage = null; state.tab = 'ledger'; state.ledgerSub = 'invest'; state.investSub = 'fund'; render(); break;
      case 'go-holdings': state.secPage = null; state.tab = 'ledger'; state.ledgerSub = 'invest'; state.investSub = 'stock'; render(); break;
      case 'go-futures': state.secPage = null; state.tab = 'ledger'; state.ledgerSub = 'invest'; state.investSub = 'futures'; render(); break;
      case 'go-accounts': state.tab = 'accounts'; render(); break;
      case 'go-auto-from-sheet': state.overlay = null; state.secPage = 'auto'; render(); break;
      case 'open-qdii-cfg': state.overlay = { type: 'qdii' }; renderOverlay(); break;
      case 'open-csv': state.overlay = { type: 'csv' }; renderOverlay(); break;
      case 'confirm-csv':
        commitTransaction({ date: '2026-12-24', type: 'expense', amount: 42.00, accountId: 'alipay', category: '餐饮', sub: '午餐', note: '麦当劳（CSV导入）' });
        commitTransaction({ date: '2026-12-20', type: 'expense', amount: 128.50, accountId: 'alipay', category: '购物', sub: '日用百货', note: '盒马鲜生（CSV导入）' });
        state.overlay = null; render(); break;
      case 'submit-trade':
        var td = state.tradeDraft; var h = D.holdings.find(function (x) { return x.id === td.holdingId; });
        var qty = parseFloat(td.qty) || 0, price = parseFloat(td.price) || h.price, fee = parseFloat(td.fee) || 0, divAmt = parseFloat(td.amount) || 0;
        var fx = h.currency === 'USD' ? 7.2 : 1;
        var txAmt = td.type === '分红' ? r2(divAmt) : r2(qty * price * fx);
        if (td.type === '买入' && qty > 0) { h.qty = r2(h.qty + qty); h.costCny = r2(h.costCny + txAmt); h.valueCny = r2(h.valueCny + txAmt); }
        else if (td.type === '卖出' && qty > 0) { var sq = Math.min(h.qty, qty); h.qty = r2(h.qty - sq); h.valueCny = Math.max(0, r2(h.valueCny - sq * price * fx)); h.realizedPnl = r2(h.realizedPnl + 120); }
        else if (td.type === '分红') { h.dividendTotal = r2(h.dividendTotal + txAmt); }
        h.holdingPnl = r2(h.valueCny - h.costCny); h.holdingPct = h.costCny > 0 ? r2((h.holdingPnl / h.costCny) * 100) : 0;
        D.investTxs.unshift({ id: 'itx_' + Date.now(), holdingId: h.id, date: td.date, time: '20:42', type: td.type, qty: td.type === '分红' ? 0 : qty, price: td.type === '分红' ? 0 : price, fee: fee, amount: txAmt, note: td.note || (td.type + '操作') });
        state.overlay = null; toast('已录入' + td.type + '并更新持仓与流水'); render(); break;
      case 'sync-binance': toast('模拟同步币安成功'); break;
      case 'reconcile-mock': toast('账户余额校准完成（模拟）'); break;
      case 'flush-outbox':
        if (!state.outbox.length) { toast('当前无待发账单'); break; }
        D.transactions.forEach(function (x) { x.offline = false; });
        var n = state.outbox.length; state.outbox = []; state.offline = false; toast('已补发 ' + n + ' 笔账单'); render(); break;
      case 'sim-float': state.overlay = { type: 'float' }; renderOverlay(); break;
      case 'accept-float': commitTransaction({ date: D.today, type: 'expense', amount: 38.50, accountId: 'wechat', category: '餐饮', sub: '咖啡奶茶', note: '瑞幸咖啡（自动记账）' }); state.overlay = null; render(); break;
      case 'edit-float': openEntrySheet({ amount: '38.50', accountId: 'wechat', category: '餐饮', sub: '咖啡奶茶', note: '瑞幸咖啡' }); break;
    }
  });

  document.addEventListener('change', function (e) {
    if (state.entryDraft) {
      if (e.target.id === 'entry-acct') state.entryDraft.accountId = e.target.value;
      if (e.target.id === 'entry-to') state.entryDraft.toAccountId = e.target.value;
      if (e.target.id === 'entry-cat') { state.entryDraft.category = e.target.value; state.entryDraft.sub = D.categories[e.target.value][0]; renderOverlay(); }
      if (e.target.id === 'entry-sub') state.entryDraft.sub = e.target.value;
      if (e.target.id === 'entry-date') state.entryDraft.date = e.target.value;
    }
  });
  document.addEventListener('input', function (e) {
    if (state.entryDraft && e.target.id === 'entry-note') state.entryDraft.note = e.target.value;
    if (state.tradeDraft) {
      if (e.target.id === 'td-qty') state.tradeDraft.qty = e.target.value;
      if (e.target.id === 'td-price') state.tradeDraft.price = e.target.value;
      if (e.target.id === 'td-amount') state.tradeDraft.amount = e.target.value;
      if (e.target.id === 'td-fee') state.tradeDraft.fee = e.target.value;
      if (e.target.id === 'td-date') state.tradeDraft.date = e.target.value;
      if (e.target.id === 'td-note') state.tradeDraft.note = e.target.value;
    }
  });

  render();
})(window.OLProto);
