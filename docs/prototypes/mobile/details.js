window.OLProto = window.OLProto || {};

(function (P) {
  function r2(n) { return Math.round(n * 100) / 100; }
  function esc(s) { return String(s == null ? '' : s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;'); }
  function categoryBadge(h) {
    if (h.category === 'stock') return '<span class="badge badge-stock">股票·' + h.marketLabel + '</span>';
    if (h.category === 'fund') return '<span class="badge badge-fund">基金·' + h.marketLabel + '</span>';
    return '<span class="badge badge-crypto">虚拟货币</span>';
  }

  // 全屏二级页：持仓详情（参照 Web PositionDetailDrawer：详细指标 + 成本线曲线 + 单标完整周日历 + 买卖流水）
  function renderHoldingDetail(ctx) {
    var D = P.DATA, C = P.Chart, st = ctx.state, money = ctx.money;
    var h = D.holdings.find(function (x) { return x.id === st.detailId; });
    if (!h) return '<div class="card xs muted">未找到该持仓</div>';

    var totalInvest = D.holdings.reduce(function (s, x) { return s + x.valueCny; }, 0) + D.futures.netEquityCny;
    var cashSum = D.accounts.filter(function (a) { return !a.archived && a.group === 'cash'; }).reduce(function (s, a) { return s + a.balance; }, 0);
    var totalAsset = totalInvest + cashSum;
    var portWeight = ((h.valueCny / Math.max(1, totalInvest)) * 100).toFixed(1);
    var allWeight = ((h.valueCny / Math.max(1, totalAsset)) * 100).toFixed(1);
    var cumPnl = r2(h.holdingPnl + h.realizedPnl + h.dividendTotal);
    var cumPct = h.costCny > 0 ? r2((cumPnl / h.costCny) * 100) : 0;
    var breakeven = h.holdingPnl < 0 ? (((h.costCny - h.valueCny) / Math.max(1, h.valueCny)) * 100).toFixed(1) : null;
    var cushion = h.holdingPnl > 0 ? (((h.valueCny - h.costCny) / Math.max(1, h.valueCny)) * 100).toFixed(1) : null;

    var dailyMap = D.holdingDaily[h.id] || {};
    var allDates = Object.keys(dailyMap).sort();
    var recentDates = allDates.slice(-30);
    var prices = allDates.map(function (d) { return dailyMap[d].price; });
    var hi = Math.max.apply(null, prices), lo = Math.min.apply(null, prices);
    var wins = 0, losses = 0, best = null, worst = null;
    allDates.forEach(function (d) {
      var row = dailyMap[d];
      if (row.nonTrading) return;
      if (row.val > 0) wins++; else if (row.val < 0) losses++;
      if (!best || row.val > best.val) best = row;
      if (!worst || row.val < worst.val) worst = row;
    });
    var winRate = (wins + losses) ? Math.round((wins / (wins + losses)) * 100) + '%' : '—';

    var ym = st.holdingCalMonth.split('-');
    var txs = D.investTxs.filter(function (x) { return x.holdingId === h.id; })
      .sort(function (a, b) { return (b.date + b.time).localeCompare(a.date + a.time); });
    var acct = D.accounts.find(function (a) { return a.id === h.accountId; });
    var selDay = dailyMap[st.selectedDate];

    return '<div class="card">' +
      '<div class="row wrap">' +
        '<div class="chips">' + categoryBadge(h) + '<span class="badge mono">' + h.code + '</span>' + (h.isEstimated ? '<span class="badge badge-warn">估</span>' : '') + '</div>' +
        '<span class="xs muted">建仓 ' + h.firstDate + ' · ' + (acct ? acct.name : '') + '</span>' +
      '</div>' +
      '<div class="row" style="margin-top:8px;align-items:flex-end">' +
        '<div><div class="xs muted">总市值 (CNY)</div><div class="hero-val mono">' + money(h.valueCny) + '</div></div>' +
        (breakeven ? '<span class="badge badge-warn">距回本需涨 +' + breakeven + '%</span>' : cushion ? '<span class="badge badge-primary">盈利安全垫 ' + cushion + '%</span>' : '') +
      '</div>' +
      '<div class="xs muted mono" style="margin-top:4px">占投资组合 ' + portWeight + '% · 占总资产 ' + allWeight + '% · ' + h.status + '</div>' +
      '<div class="chips" style="margin-top:10px">' +
        '<button type="button" class="btn-buy" data-trade-type="买入" data-trade-hid="' + h.id + '">买入 / 加仓</button>' +
        '<button type="button" class="btn-sell" data-trade-type="卖出" data-trade-hid="' + h.id + '">卖出 / 减仓</button>' +
        '<button type="button" class="btn-outline" data-trade-type="分红" data-trade-hid="' + h.id + '">记分红</button>' +
        (h.isEstimated ? '<button type="button" class="btn-outline" data-action="open-qdii-cfg">QDII 估值设置</button>' : '') +
      '</div>' +
    '</div>' +

    '<div class="card"><div class="card-head"><span class="card-title">持仓核心指标</span><span class="xs muted">币种 ' + h.currency + '</span></div>' +
      '<div class="grid-3">' +
        '<div class="kpi-box"><div class="kpi-label">持有收益</div><div class="kpi-val mono ' + (h.holdingPnl >= 0 ? 'up' : 'down') + '">' + C.fmtCompact(h.holdingPnl, { signed: true, privacy: st.privacy }) + '</div><div class="kpi-sub mono ' + (h.holdingPct >= 0 ? 'up' : 'down') + '">' + (h.holdingPct >= 0 ? '+' : '') + h.holdingPct + '%</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">累计收益</div><div class="kpi-val mono ' + (cumPnl >= 0 ? 'up' : 'down') + '">' + C.fmtCompact(cumPnl, { signed: true, privacy: st.privacy }) + '</div><div class="kpi-sub mono ' + (cumPct >= 0 ? 'up' : 'down') + '">' + (cumPct >= 0 ? '+' : '') + cumPct + '%</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">持仓总成本</div><div class="kpi-val mono">' + C.fmtCompact(h.costCny, { privacy: st.privacy }) + '</div><div class="kpi-sub muted mono">' + h.qty + ' 份/股</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">昨日收益</div><div class="kpi-val mono ' + (h.yesterdayPnl >= 0 ? 'up' : 'down') + '">' + C.fmtCompact(h.yesterdayPnl, { signed: true, privacy: st.privacy }) + '</div><div class="kpi-sub mono ' + (h.yesterdayPct >= 0 ? 'up' : 'down') + '">' + (h.yesterdayPct >= 0 ? '+' : '') + h.yesterdayPct + '%</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">今日收益</div><div class="kpi-val mono ' + (h.dayPnl >= 0 ? 'up' : 'down') + '">' + C.fmtCompact(h.dayPnl, { signed: true, privacy: st.privacy }) + '</div><div class="kpi-sub mono ' + (h.dayPct >= 0 ? 'up' : 'down') + '">' + (h.dayPct >= 0 ? '+' : '') + h.dayPct + '%</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">均价 → 现价</div><div class="kpi-val mono">' + h.price + '</div><div class="kpi-sub muted mono">均 ' + h.avgCost + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">区间高 / 低</div><div class="kpi-val mono">' + hi + '</div><div class="kpi-sub muted mono">低 ' + lo + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">上涨天数占比</div><div class="kpi-val mono">' + winRate + '</div><div class="kpi-sub muted mono">' + wins + '涨/' + losses + '跌</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">' + (h.currency !== 'CNY' ? '涨跌 / 汇率' : '已实现 / 分红') + '</div><div class="kpi-val mono">' + (h.currency !== 'CNY' ? C.fmtCompact(h.pricePnl, { signed: true, privacy: st.privacy }) : C.fmtCompact(h.realizedPnl, { signed: true, privacy: st.privacy })) + '</div><div class="kpi-sub muted mono">' + (h.currency !== 'CNY' ? '汇 ' + C.fmtCompact(h.fxPnl, { signed: true, privacy: st.privacy }) : '红 ' + C.fmtCompact(h.dividendTotal, { privacy: st.privacy })) + '</div></div>' +
      '</div></div>' +

    '<div class="card"><div class="card-head"><span class="card-title">价格走势（近30日）</span><span class="xs muted">虚线=持仓均价</span></div>' +
      C.renderLineChart({
        dates: recentDates,
        series: [{ label: h.code + ' 价格', color: 'var(--primary)', values: recentDates.map(function (d) { return dailyMap[d].price; }) }],
        refLine: { value: h.avgCost, label: '均价 ' + h.avgCost },
        selectedDate: st.selectedDate, scope: 'holding_detail', privacy: false
      }) + '</div>' +

    '<div class="card">' +
      '<div class="card-head"><span class="card-title">单标的月度收益日历</span>' +
        (best && worst ? '<span class="xs muted mono">最佳 <b class="up">' + C.fmtCompact(best.val, { signed: true, privacy: st.privacy }) + '</b> · 最差 <b class="down">' + C.fmtCompact(worst.val, { signed: true, privacy: st.privacy }) + '</b></span>' : '') +
      '</div>' +
      C.renderCalendar({ year: Number(ym[0]), month: Number(ym[1]), map: dailyMap, selectedDate: st.selectedDate, kind: 'invest', scope: 'holding_detail', today: D.today, privacy: st.privacy }) +
      (selDay ? '<div class="xs muted mono" style="margin-top:6px">已选 ' + selDay.date + '：' + (selDay.nonTrading ? '休市' : '盈亏 ' + money(selDay.val, { signed: true }) + ' (' + (selDay.pct >= 0 ? '+' : '') + selDay.pct + '%)') + '</div>' : '') +
    '</div>' +

    '<div class="card">' +
      '<div class="card-head"><span class="card-title">买卖与分红流水（' + txs.length + '笔）</span><button type="button" class="card-link" data-trade-type="买入" data-trade-hid="' + h.id + '">+ 记一笔交易</button></div>' +
      (txs.length ? txs.map(function (tx) {
        var bCls = tx.type === '买入' ? 'badge-primary' : tx.type === '卖出' ? 'badge-warn' : '';
        return '<div class="list-item">' +
          '<div class="list-main"><div class="list-title"><span class="badge ' + bCls + '">' + tx.type + '</span> ' + esc(tx.note || tx.type) + '</div>' +
          '<div class="list-sub mono">' + tx.date + ' ' + tx.time + (tx.qty > 0 ? ' · ' + tx.qty + ' 份 × ' + tx.price : '') + (tx.fee > 0 ? ' · 费 ' + tx.fee : '') + '</div></div>' +
          '<div class="row-l"><span class="mono sm b">' + money(tx.amount, { decimals: 0 }) + '</span><button type="button" class="btn-xs danger" data-del-itx="' + tx.id + '">删</button></div></div>';
      }).join('') : '<div class="xs muted">暂无该持仓交易流水</div>') +
    '</div>';
  }

  // 全屏二级页：账户详情（时间范围 + 完整周日历统计 + 余额曲线统计 + 账户流水）
  function renderAccountDetail(ctx) {
    var D = P.DATA, C = P.Chart, st = ctx.state, money = ctx.money;
    var a = D.accounts.find(function (x) { return x.id === st.detailId; });
    if (!a) return '<div class="card xs muted">未找到该账户</div>';

    var rng = st.ranges.acct_detail;
    var dailyMap = D.accountDaily[a.id] || {};
    var rangeDates = Object.keys(dailyMap).filter(function (d) { return d >= rng.start && d <= rng.end; }).sort();
    var inflow = r2(rangeDates.reduce(function (s, d) { return s + dailyMap[d].inflow; }, 0));
    var outflow = r2(rangeDates.reduce(function (s, d) { return s + dailyMap[d].outflow; }, 0));
    var net = r2(inflow - outflow);
    var usedPct = a.creditLimit ? Math.round((Math.abs(a.balance) / a.creditLimit) * 100) : 0;

    var calYm = rng.calMonth.split('-');
    var statBody = '';
    if (st.acctDetailView === 'calendar') {
      statBody = '<div class="card"><div class="card-head"><span class="card-title">每日资金净变动日历</span><span class="xs muted">点跨月日自动切月</span></div>' +
        C.renderCalendar({ year: Number(calYm[0]), month: Number(calYm[1]), map: dailyMap, selectedDate: st.selectedDate, kind: 'account', scope: 'acct_detail', today: D.today, privacy: st.privacy }) +
        '</div>';
    } else {
      statBody = '<div class="card"><div class="card-head"><span class="card-title">账户余额走势曲线</span><span class="xs muted">' + rng.start.slice(5) + ' ~ ' + rng.end.slice(5) + '</span></div>' +
        C.renderLineChart({ dates: rangeDates, series: [{ label: a.name + ' 余额', color: 'var(--primary)', values: rangeDates.map(function (d) { return dailyMap[d].balance; }) }], selectedDate: st.selectedDate, scope: 'acct_detail', privacy: st.privacy }) +
        '</div>';
    }

    var txList = D.transactions.filter(function (t) {
      if (t.accountId !== a.id && t.toAccountId !== a.id) return false;
      if (st.acctFilterByDay) return t.date === st.selectedDate;
      return t.date >= rng.start && t.date <= rng.end;
    }).sort(function (x, y) { return (y.date + y.time).localeCompare(x.date + x.time); });

    return '<div class="card">' +
      '<div class="row"><div class="row-l"><span class="badge">' + (a.archived ? '已归档' : a.note) + '</span>' + (a.group === 'credit' ? '<span class="badge badge-warn">待还</span>' : '') + '</div>' +
        (a.group === 'invest' ? '<button type="button" class="card-link" data-action="go-holdings">查看持仓 ›</button>' : '') + '</div>' +
      '<div class="hero-val mono" style="margin-top:4px">' + (a.balance < 0 ? '−' + money(Math.abs(a.balance)) : money(a.balance)) + '</div>' +
      (a.creditLimit ? '<div class="progress" style="margin-top:6px"><span style="width:' + usedPct + '%;background:var(--warning)"></span></div><div class="xs muted mono" style="margin-top:3px">信用额度 ' + money(a.creditLimit, { decimals: 0 }) + ' · 已用 ' + usedPct + '% · 剩 ' + a.dueDays + ' 天还款</div>' : '') +
      '<div class="kpi-row-4" style="margin-top:9px;grid-template-columns:repeat(3,1fr)">' +
        '<div class="kpi-box"><div class="kpi-label">区间流入</div><div class="kpi-val mono income">+' + C.fmtCompact(inflow, { privacy: st.privacy }) + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">区间流出</div><div class="kpi-val mono">−' + C.fmtCompact(outflow, { privacy: st.privacy }) + '</div></div>' +
        '<div class="kpi-box"><div class="kpi-label">净变动</div><div class="kpi-val mono ' + (net >= 0 ? 'up' : 'down') + '">' + C.fmtCompact(net, { signed: true, privacy: st.privacy }) + '</div></div>' +
      '</div>' +
      '<div class="chips" style="margin-top:9px">' +
        '<button type="button" class="btn-primary" style="height:28px" data-entry-acct="' + a.id + '">记一笔</button>' +
        (a.group === 'credit' ? '<button type="button" class="btn-outline" style="height:28px" data-repay-acct="' + a.id + '">一键还款</button>' : '<button type="button" class="btn-outline" style="height:28px" data-transfer-acct="' + a.id + '">资金划转</button>') +
        '<button type="button" class="btn-outline" style="height:28px" data-action="reconcile-mock">校准对账</button>' +
      '</div>' +
    '</div>' +

    ctx.renderDateRangeBar('acct_detail') +

    '<div class="seg">' +
      '<button type="button" class="' + (st.acctDetailView === 'calendar' ? 'active' : '') + '" data-acct-dview="calendar">日历统计</button>' +
      '<button type="button" class="' + (st.acctDetailView === 'curve' ? 'active' : '') + '" data-acct-dview="curve">曲线统计</button>' +
    '</div>' +

    statBody +

    '<div class="card">' +
      '<div class="card-head"><span class="card-title">账户流水（' + txList.length + '笔）</span>' +
        '<button type="button" class="chip' + (st.acctFilterByDay ? ' active' : '') + '" data-action="toggle-acct-day-filter">' + (st.acctFilterByDay ? '仅看 ' + st.selectedDate.slice(5) + ' ×' : '筛选选中日') + '</button>' +
      '</div>' +
      (txList.length ? txList.map(function (t) {
        return '<button type="button" class="list-item" data-open-tx="' + t.id + '">' +
          '<div class="list-main"><div class="list-title">' + esc(t.category) + ' · ' + esc(t.sub) + '</div><div class="list-sub">' + t.date + ' ' + t.time + ' · ' + esc(t.note || '无备注') + '</div></div>' +
          '<div class="list-right mono sm b ' + (t.type === 'income' ? 'income' : t.type === 'transfer' ? 'muted' : '') + '">' + (t.type === 'income' ? '+' : t.type === 'transfer' ? '⇄' : '−') + money(t.amount) + '</div></button>';
      }).join('') : '<div class="xs muted">当前范围暂无该账户流水</div>') +
    '</div>';
  }

  P.Details = {
    categoryBadge: categoryBadge,
    renderHoldingDetail: renderHoldingDetail,
    renderAccountDetail: renderAccountDetail
  };
})(window.OLProto);
