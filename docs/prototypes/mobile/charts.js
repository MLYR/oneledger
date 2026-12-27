window.OLProto = window.OLProto || {};

(function (P) {
  function fmtMoney(val, opts) {
    opts = opts || {};
    if (opts.privacy && !opts.allowPrivacy) return '****';
    var n = Number(val) || 0;
    var sign = opts.signed ? (n > 0 ? '+' : n < 0 ? '−' : '') : (n < 0 ? '−' : '');
    var abs = Math.abs(n);
    var fixed = opts.decimals != null ? abs.toFixed(opts.decimals) : abs.toFixed(2);
    var parts = fixed.split('.');
    parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ',');
    var prefix = opts.symbol === false ? '' : '¥';
    return sign + prefix + parts.join('.');
  }

  function fmtCompact(val, opts) {
    opts = opts || {};
    if (opts.privacy) return '****';
    var n = Number(val) || 0;
    var sign = opts.signed ? (n > 0 ? '+' : n < 0 ? '-' : '') : (n < 0 ? '-' : '');
    var abs = Math.abs(n);
    if (abs >= 10000) return sign + (abs / 10000).toFixed(1) + 'w';
    if (abs >= 1000) return sign + (abs / 1000).toFixed(1) + 'k';
    return sign + Math.round(abs);
  }

  function fmtDateStr(y, m, d) {
    return y + '-' + String(m).padStart(2, '0') + '-' + String(d).padStart(2, '0');
  }

  function renderMiniLine(values, color) {
    if (!values || values.length < 2) return '';
    var w = 112, h = 34, p = 3;
    var min = Math.min.apply(null, values), max = Math.max.apply(null, values);
    var span = max - min || 1;
    var pts = values.map(function (v, i) {
      return (p + (i / (values.length - 1)) * (w - p * 2)).toFixed(1) + ',' +
        (h - p - ((v - min) / span) * (h - p * 2)).toFixed(1);
    }).join(' ');
    return '<svg viewBox="0 0 ' + w + ' ' + h + '" width="112" height="34" aria-hidden="true">' +
      '<polyline fill="none" stroke="' + color + '" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" points="' + pts + '"/></svg>';
  }

  // 纯曲线图（支持多条线、可选水平成本参考线 refLine、点击任意日期联动详情）
  function renderLineChart(cfg) {
    var dates = cfg.dates || [];
    var series = cfg.series || [];
    if (!dates.length || !series.length) return '<div class="muted xs">当前日期范围暂无曲线数据</div>';

    var w = 340, h = 158, pl = 44, pr = 16, pt = 12, pb = 22;
    var cw = w - pl - pr, ch = h - pt - pb;
    var all = [];
    series.forEach(function (s) { s.values.forEach(function (v) { all.push(v); }); });
    if (cfg.refLine != null) all.push(cfg.refLine.value);
    var min = Math.min.apply(null, all), max = Math.max.apply(null, all);
    if (min === max) { min -= 10; max += 10; }
    var pad = (max - min) * 0.12;
    min -= pad; max += pad;
    var span = max - min || 1;

    function xAt(i) { return dates.length === 1 ? pl + cw / 2 : pl + (i / (dates.length - 1)) * cw; }
    function yAt(v) { return pt + ch - ((v - min) / span) * ch; }

    var grid = [0, 0.5, 1].map(function (t) {
      var val = min + (max - min) * t;
      var y = yAt(val).toFixed(1);
      var lbl = cfg.privacy ? '****' : cfg.decimals != null ? val.toFixed(cfg.decimals) : Math.abs(max - min) < 20 ? val.toFixed(2) : fmtCompact(val);
      return '<line x1="' + pl + '" y1="' + y + '" x2="' + (w - pr) + '" y2="' + y + '" stroke="var(--border)" stroke-dasharray="3,3"/>' +
        '<text x="' + (pl - 4) + '" y="' + (Number(y) + 3) + '" text-anchor="end" font-size="9" fill="var(--text-dim)">' + lbl + '</text>';
    }).join('');

    var refHtml = '';
    if (cfg.refLine != null) {
      var ry = yAt(cfg.refLine.value).toFixed(1);
      refHtml = '<line x1="' + pl + '" y1="' + ry + '" x2="' + (w - pr) + '" y2="' + ry + '" stroke="var(--warning)" stroke-dasharray="4,3" stroke-width="1.3"/>' +
        '<text x="' + (w - pr) + '" y="' + (Number(ry) - 3) + '" text-anchor="end" font-size="8.5" fill="var(--warning)">' + cfg.refLine.label + '</text>';
    }

    var lines = series.map(function (s) {
      var pts = s.values.map(function (v, i) { return xAt(i).toFixed(1) + ',' + yAt(v).toFixed(1); }).join(' ');
      return '<polyline fill="none" stroke="' + s.color + '" stroke-width="' + (s.width || 2) + '" stroke-linejoin="round" points="' + pts + '"/>';
    }).join('');

    var selIdx = dates.indexOf(cfg.selectedDate);
    var marker = '';
    if (selIdx >= 0) {
      var sx = xAt(selIdx).toFixed(1);
      marker += '<line x1="' + sx + '" y1="' + pt + '" x2="' + sx + '" y2="' + (h - pb) + '" stroke="var(--primary)" stroke-dasharray="2,2" stroke-width="1"/>';
      series.forEach(function (s) {
        marker += '<circle cx="' + sx + '" cy="' + yAt(s.values[selIdx]).toFixed(1) + '" r="3.5" fill="' + s.color + '" stroke="var(--card)" stroke-width="1.5"/>';
      });
    }

    var idxs = [0, Math.floor((dates.length - 1) / 2), dates.length - 1].filter(function (v, i, a) { return a.indexOf(v) === i; });
    var xLabels = idxs.map(function (idx, pos) {
      var anchor = pos === 0 ? 'start' : pos === idxs.length - 1 ? 'end' : 'middle';
      return '<text x="' + xAt(idx).toFixed(1) + '" y="' + (h - 6) + '" text-anchor="' + anchor + '" font-size="9" fill="var(--text-dim)">' + dates[idx].slice(5) + '</text>';
    }).join('');

    var colW = dates.length > 1 ? cw / (dates.length - 1) : cw;
    var hits = dates.map(function (d, i) {
      return '<rect x="' + (xAt(i) - colW / 2).toFixed(1) + '" y="' + pt + '" width="' + colW.toFixed(1) + '" height="' + ch + '" fill="transparent" style="cursor:pointer" data-pick-date="' + d + '" data-pick-scope="' + cfg.scope + '"/>';
    }).join('');

    var legend = '<div class="chips" style="margin-top:4px">' + series.map(function (s) {
      return '<span class="xs muted row-l"><i class="dot" style="background:' + s.color + '"></i>' + s.label + '</span>';
    }).join('') + '</div>';

    return '<div class="chart-box"><svg viewBox="0 0 ' + w + ' ' + h + '" role="img" aria-label="趋势曲线">' + grid + refHtml + lines + marker + xLabels + hits + '</svg>' + legend + '</div>';
  }

  function renderDonutChart(cfg) {
    var slices = cfg.slices || [];
    var total = slices.reduce(function (s, x) { return s + x.value; }, 0);
    if (total <= 0) return '<div class="muted xs">当前范围暂无分类支出</div>';
    var r = 38, cx = 50, cy = 50, circ = 2 * Math.PI * r, offset = 0;
    var arcs = slices.map(function (sl) {
      var len = Math.max(0.5, (sl.value / total) * circ);
      var active = cfg.activeKey === sl.key;
      var el = '<circle cx="' + cx + '" cy="' + cy + '" r="' + r + '" fill="none" stroke="' + sl.color + '" stroke-width="' + (active ? 16 : 13) + '" ' +
        'stroke-dasharray="' + len.toFixed(2) + ' ' + circ.toFixed(2) + '" stroke-dashoffset="' + (-offset).toFixed(2) + '" ' +
        'transform="rotate(-90 ' + cx + ' ' + cy + ')" style="cursor:pointer" data-donut-key="' + sl.key + '"/>';
      offset += len;
      return el;
    }).join('');
    var center = '<text x="50" y="48" text-anchor="middle" font-size="8" fill="var(--text-dim)">' + (cfg.centerLabel || '总计') + '</text>' +
      '<text x="50" y="59" text-anchor="middle" font-size="9.5" font-weight="700" fill="var(--text)">' + fmtCompact(total, { privacy: cfg.privacy }) + '</text>';
    var legend = slices.map(function (sl) {
      var pct = ((sl.value / total) * 100).toFixed(1) + '%';
      return '<button type="button" class="row xs" style="text-align:left;padding:2px 4px;border-radius:6px;' + (cfg.activeKey === sl.key ? 'background:var(--primary-soft)' : '') + '" data-donut-key="' + sl.key + '">' +
        '<span class="row-l"><i class="dot" style="background:' + sl.color + '"></i><span>' + sl.label + '</span></span>' +
        '<span class="mono muted">' + pct + '</span></button>';
    }).join('');
    return '<div class="donut-wrap"><svg viewBox="0 0 100 100" width="100" height="100" style="flex-shrink:0">' + arcs + center + '</svg><div class="donut-legend">' + legend + '</div></div>';
  }

  // 完整周 7 列日历（周一~周日）：首尾补全上月尾/下月初日期，点跨月有效日期自动跳月！
  function renderCalendar(cfg) {
    var year = cfg.year, month = cfg.month;
    var firstDay = new Date(year, month - 1, 1);
    var firstDow = firstDay.getDay();
    var leadBlanks = firstDow === 0 ? 6 : firstDow - 1; // 周一开头
    var daysInMonth = new Date(year, month, 0).getDate();
    var totalCells = Math.ceil((leadBlanks + daysInMonth) / 7) * 7;
    var startDate = new Date(year, month - 1, 1 - leadBlanks);
    var curYm = year + '-' + String(month).padStart(2, '0');

    var nav = '<div class="cal-nav">' +
      '<button type="button" class="cal-month-btn" data-cal-shift="-1" data-cal-scope="' + cfg.scope + '"' + (curYm <= '2026-10' ? ' disabled' : '') + ' aria-label="上个月">‹</button>' +
      '<span class="sm b mono">' + year + '年' + month + '月</span>' +
      '<button type="button" class="cal-month-btn" data-cal-shift="1" data-cal-scope="' + cfg.scope + '"' + (curYm >= '2026-12' ? ' disabled' : '') + ' aria-label="下个月">›</button>' +
      '</div>';

    var headers = ['一', '二', '三', '四', '五', '六', '日'].map(function (w) { return '<div>' + w + '</div>'; }).join('');
    var cells = '';

    for (var i = 0; i < totalCells; i++) {
      var dt = new Date(startDate.getFullYear(), startDate.getMonth(), startDate.getDate() + i);
      var dy = dt.getFullYear(), dm = dt.getMonth() + 1, dd = dt.getDate();
      var ds = fmtDateStr(dy, dm, dd);
      var isOther = dm !== month || dy !== year;
      var cell = cfg.map[ds];
      var dayLabel = isOther ? (dm + '/' + dd) : String(dd);

      if (!cell || ds > cfg.today) {
        cells += '<div class="cal-cell future' + (isOther ? ' other-month' : '') + '"><span class="cal-d">' + dayLabel + '</span><span class="cal-s">' + (ds > cfg.today ? '未来' : '') + '</span></div>';
        continue;
      }

      var sel = cfg.selectedDate === ds ? ' selected' : '';
      var cls = 'cal-cell' + (isOther ? ' other-month' : '') + sel;
      var line1 = '', line2 = '', valCls = '';

      if (cfg.kind === 'asset') {
        if (cell.delta > 0) valCls = 'up';
        else if (cell.delta < 0) valCls = 'down';
        line1 = fmtCompact(cell.netWorth, { privacy: cfg.privacy });
        line2 = fmtCompact(cell.delta, { signed: true, privacy: cfg.privacy });
      } else if (cfg.kind === 'account') {
        if (cell.net > 0) valCls = 'up';
        else if (cell.net < 0) valCls = 'down';
        line1 = cell.net !== 0 ? fmtCompact(cell.net, { signed: true, privacy: cfg.privacy }) : '0';
        line2 = fmtCompact(cell.balance, { privacy: cfg.privacy });
      } else if (cfg.kind === 'invest') {
        if (cell.nonTrading) {
          line1 = '休'; line2 = '';
        } else {
          if (cell.val > 0) { cls += ' up-bg'; valCls = 'up'; }
          else if (cell.val < 0) { cls += ' down-bg'; valCls = 'down'; }
          line1 = fmtCompact(cell.val, { signed: true, privacy: cfg.privacy });
          line2 = cell.cryptoOnlyWeekend ? '币' : '';
        }
      } else {
        var exp = cell.expense || 0, inc = cell.income || 0;
        if (exp >= 2000) cls += ' exp-3';
        else if (exp >= 400) cls += ' exp-2';
        else if (exp > 0) cls += ' exp-1';
        line1 = exp > 0 ? '-' + fmtCompact(exp, { privacy: cfg.privacy }) : '';
        line2 = inc > 0 ? '+' + fmtCompact(inc, { privacy: cfg.privacy }) : '';
      }

      cells += '<button type="button" class="' + cls + '" data-pick-date="' + ds + '" data-pick-scope="' + cfg.scope + '"' + (isOther ? ' data-other-month="1"' : '') + '>' +
        '<span class="cal-d">' + dayLabel + '</span>' +
        '<span class="cal-v mono ' + valCls + '">' + line1 + '</span>' +
        '<span class="cal-s mono ' + (cfg.kind === 'expense' && line2 ? 'income' : '') + '">' + line2 + '</span>' +
        '</button>';
    }
    return nav + '<div class="cal-week">' + headers + '</div><div class="cal-grid">' + cells + '</div>';
  }

  P.Chart = {
    fmtMoney: fmtMoney,
    fmtCompact: fmtCompact,
    renderMiniLine: renderMiniLine,
    renderLineChart: renderLineChart,
    renderDonutChart: renderDonutChart,
    renderCalendar: renderCalendar
  };
})(window.OLProto);
