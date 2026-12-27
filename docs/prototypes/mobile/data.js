window.OLProto = window.OLProto || {};

(function (P) {
  function seeded(seed) {
    var s = seed % 2147483647;
    if (s <= 0) s += 2147483646;
    return function () { s = (s * 16807) % 2147483647; return (s - 1) / 2147483646; };
  }
  function r2(n) { return Math.round(n * 100) / 100; }
  function pad2(n) { return String(n).padStart(2, '0'); }

  var TODAY = '2026-12-26';
  var MIN_DATE = '2026-10-01';

  var CATEGORIES = {
    '餐饮': ['早餐', '午餐', '晚餐', '咖啡奶茶'],
    '购物': ['日用百货', '数码配件', '服饰'],
    '交通': ['地铁公交', '打车', '加油停车'],
    '居住': ['房租', '水电燃气', '网络物业'],
    '娱乐': ['订阅会员', '影音游戏', '聚会'],
    '收入': ['工资', '副业', '理财分红']
  };

  var ACCOUNTS = [
    { id: 'cmb_debit', name: '招商储蓄卡', group: 'cash', balance: 68420.50, creditLimit: 0, dueDays: 0, archived: false, note: '工资卡' },
    { id: 'alipay', name: '支付宝余额宝', group: 'cash', balance: 42310.20, creditLimit: 0, dueDays: 0, archived: false, note: '活期理财' },
    { id: 'wechat', name: '微信零钱', group: 'cash', balance: 5890.00, creditLimit: 0, dueDays: 0, archived: false, note: '日常零花' },
    { id: 'futu', name: '富途证券', group: 'invest', balance: 185200.00, creditLimit: 0, dueDays: 0, archived: false, note: '美股/港股' },
    { id: 'ibkr', name: '盈透证券', group: 'invest', balance: 142860.00, creditLimit: 0, dueDays: 0, archived: false, note: 'A股/基金' },
    { id: 'binance', name: '币安统一账户', group: 'invest', balance: 112640.00, creditLimit: 0, dueDays: 0, archived: false, note: '现货 + 合约' },
    { id: 'cmb_credit', name: '招商信用卡', group: 'credit', balance: -4820.30, creditLimit: 50000, dueDays: 3, archived: false, note: '每月29日还款' },
    { id: 'huabei', name: '蚂蚁花呗', group: 'credit', balance: -1290.00, creditLimit: 20000, dueDays: 14, archived: false, note: '每月9日还款' },
    { id: 'old_card', name: '建设银行旧卡', group: 'cash', balance: 0.00, creditLimit: 0, dueDays: 0, archived: true, note: '已归档' }
  ];

  // category: stock | fund | crypto；包含长名称示例、昨日/今日/持有/累计收益及收益率
  var HOLDINGS = [
    {
      id: 'h_nvda', name: '英伟达', code: 'NVDA', category: 'stock', market: 'us', marketLabel: '美股',
      accountId: 'futu', currency: 'USD', qty: 18, avgCost: 109.72, price: 142.50, valueCny: 109400, costCny: 84200,
      yesterdayPnl: 980.00, yesterdayPct: 0.90, dayPnl: 1620.00, dayPct: 1.50,
      holdingPnl: 25200.00, holdingPct: 29.93, realizedPnl: 3600.00, dividendTotal: 210.00,
      pricePnl: 23400.00, fxPnl: 1800.00, status: '盘后结算', isEstimated: false, firstDate: '2026-03-12'
    },
    {
      id: 'h_aapl', name: '苹果', code: 'AAPL', category: 'stock', market: 'us', marketLabel: '美股',
      accountId: 'futu', currency: 'USD', qty: 42, avgCost: 229.05, price: 251.20, valueCny: 75800, costCny: 69100,
      yesterdayPnl: 520.00, yesterdayPct: 0.69, dayPnl: -410.00, dayPct: -0.54,
      holdingPnl: 6700.00, holdingPct: 9.70, realizedPnl: 1200.00, dividendTotal: 640.00,
      pricePnl: 5800.00, fxPnl: 900.00, status: '盘后结算', isEstimated: false, firstDate: '2026-01-18'
    },
    {
      id: 'h_moutai', name: '贵州茅台', code: '600519', category: 'stock', market: 'a', marketLabel: 'A股',
      accountId: 'ibkr', currency: 'CNY', qty: 30, avgCost: 1640.00, price: 1568.00, valueCny: 47040, costCny: 49200,
      yesterdayPnl: -240.00, yesterdayPct: -0.51, dayPnl: 360.00, dayPct: 0.77,
      holdingPnl: -2160.00, holdingPct: -4.39, realizedPnl: 850.00, dividendTotal: 1120.00,
      pricePnl: -2160.00, fxPnl: 0, status: '12-25 收盘', isEstimated: false, firstDate: '2025-11-04'
    },
    {
      id: 'h_catl', name: '宁德时代', code: '300750', category: 'stock', market: 'a', marketLabel: 'A股',
      accountId: 'ibkr', currency: 'CNY', qty: 120, avgCost: 230.00, price: 268.50, valueCny: 32220, costCny: 27600,
      yesterdayPnl: 480.00, yesterdayPct: 1.51, dayPnl: -210.00, dayPct: -0.65,
      holdingPnl: 4620.00, holdingPct: 16.74, realizedPnl: 620.00, dividendTotal: 280.00,
      pricePnl: 4620.00, fxPnl: 0, status: '12-25 收盘', isEstimated: false, firstDate: '2026-04-20'
    },
    {
      id: 'h_nasdaq', name: '广发纳斯达克100ETF联接(QDII)A', code: '016452', category: 'fund', market: 'qdii', marketLabel: 'QDII',
      accountId: 'ibkr', currency: 'CNY', qty: 26500, avgCost: 1.3887, price: 1.5600, valueCny: 41340, costCny: 36800,
      yesterdayPnl: 310.00, yesterdayPct: 0.76, dayPnl: 520.00, dayPct: 1.27,
      holdingPnl: 4540.00, holdingPct: 12.34, realizedPnl: 480.00, dividendTotal: 0,
      pricePnl: 3890.00, fxPnl: 650.00, status: '盘中估算', isEstimated: true,
      qdiiTier: 'Tier 2 重仓穿透', baseNavDate: '2026-12-24', proxy: 'QQQ · 92%权重', firstDate: '2025-10-15'
    },
    {
      id: 'h_hs300', name: '易方达沪深300ETF联接发起式A', code: '110020', category: 'fund', market: 'fund', marketLabel: '公募',
      accountId: 'ibkr', currency: 'CNY', qty: 15200, avgCost: 1.4145, price: 1.4645, valueCny: 22260, costCny: 21500,
      yesterdayPnl: -60.00, yesterdayPct: -0.27, dayPnl: 95.00, dayPct: 0.43,
      holdingPnl: 760.00, holdingPct: 3.53, realizedPnl: 210.00, dividendTotal: 340.00,
      pricePnl: 760.00, fxPnl: 0, status: '待开盘', isEstimated: false, firstDate: '2025-08-19'
    },
    {
      id: 'h_btc', name: '比特币现货 (Bitcoin)', code: 'BTC', category: 'crypto', market: 'crypto', marketLabel: '虚拟货币',
      accountId: 'binance', currency: 'USD', qty: 0.115, avgCost: 77826.00, price: 97200.00, valueCny: 80500, costCny: 64500,
      yesterdayPnl: 880.00, yesterdayPct: 1.11, dayPnl: 1240.00, dayPct: 1.56,
      holdingPnl: 16000.00, holdingPct: 24.81, realizedPnl: 2150.00, dividendTotal: 0,
      pricePnl: 15200.00, fxPnl: 800.00, status: '7×24 实时', isEstimated: false, firstDate: '2026-02-02'
    }
  ];

  var FUTURES = {
    netEquityCny: 32140.00,
    unrealizedPnl: 1860.40,
    dayPnl: 640.20,
    uniMMR: 14.82,
    positions: [
      { id: 'f_btc', symbol: 'BTCUSDT 永续', side: '多', leverage: '5x', qty: '0.08 BTC', entryPrice: '93,420', breakEven: '93,510', markPrice: '97,200', liqPrice: '76,880', margin: '10,880.00', maintMargin: '620.00', openOrderNotional: '14,200.00', unrealized: 2180.40, roe: '+20.04%' },
      { id: 'f_eth', symbol: 'ETHUSDT 永续', side: '空', leverage: '3x', qty: '1.2 ETH', entryPrice: '3,410', breakEven: '3,402', markPrice: '3,448', liqPrice: '4,420', margin: '9,940.00', maintMargin: '410.00', openOrderNotional: '0.00', unrealized: -320.00, roe: '-3.22%' }
    ],
    trades: [
      { time: '12-26 14:22', symbol: 'BTCUSDT', side: '买入平空', qty: '0.03', price: '96,120', pnl: 342.00 },
      { time: '12-25 22:08', symbol: 'BTCUSDT', side: '买入开多', qty: '0.08', price: '93,420', pnl: 0 },
      { time: '12-24 09:15', symbol: 'ETHUSDT', side: '卖出开空', qty: '1.20', price: '3,410', pnl: 0 }
    ],
    incomes: [
      { time: '12-26 08:00', symbol: 'BTCUSDT', type: '资金费率', amount: -18.40 },
      { time: '12-26 08:00', symbol: 'ETHUSDT', type: '资金费率', amount: 11.20 },
      { time: '12-25 16:00', symbol: 'BTCUSDT', type: '已实现盈亏', amount: 425.00 }
    ]
  };

  // 每笔买卖/分红/初始建仓流水（绑定 holdingId，供持仓详情页直接展示与增删）
  var INVEST_TXS = [
    { id: 'itx1', holdingId: 'h_nvda', date: '2026-12-25', time: '22:35', type: '买入', qty: 3, price: 139.20, fee: 1.99, amount: 3008.00, note: '美股回调定投' },
    { id: 'itx2', holdingId: 'h_nvda', date: '2026-11-18', time: '23:10', type: '买入', qty: 5, price: 128.40, fee: 1.99, amount: 4622.00, note: '财报前加仓' },
    { id: 'itx3', holdingId: 'h_nvda', date: '2026-10-12', time: '22:05', type: '卖出', qty: 2, price: 134.80, fee: 2.15, amount: 1940.00, note: '逢高止盈部分' },
    { id: 'itx4', holdingId: 'h_nvda', date: '2026-03-12', time: '21:40', type: '初始建仓', qty: 12, price: 96.50, fee: 2.50, amount: 8340.00, note: '首次建仓' },
    { id: 'itx5', holdingId: 'h_aapl', date: '2026-12-22', time: '09:00', type: '分红', qty: 0, price: 0, fee: 0, amount: 185.60, note: '季度现金分红' },
    { id: 'itx6', holdingId: 'h_aapl', date: '2026-10-20', time: '22:20', type: '买入', qty: 12, price: 236.50, fee: 1.99, amount: 20430.00, note: '长线加仓' },
    { id: 'itx7', holdingId: 'h_moutai', date: '2026-12-18', time: '14:40', type: '卖出', qty: 10, price: 1560.00, fee: 18.20, amount: 15600.00, note: '波段减仓10股' },
    { id: 'itx8', holdingId: 'h_moutai', date: '2026-10-28', time: '10:15', type: '买入', qty: 10, price: 1585.00, fee: 12.00, amount: 15850.00, note: '低吸补仓' },
    { id: 'itx9', holdingId: 'h_catl', date: '2026-11-26', time: '13:30', type: '买入', qty: 40, price: 248.00, fee: 8.50, amount: 9920.00, note: '行业反弹加仓' },
    { id: 'itx10', holdingId: 'h_nasdaq', date: '2026-12-20', time: '15:00', type: '买入', qty: 3200, price: 1.5400, fee: 4.92, amount: 4928.00, note: '周定投' },
    { id: 'itx11', holdingId: 'h_nasdaq', date: '2026-11-20', time: '15:00', type: '买入', qty: 3300, price: 1.4900, fee: 4.91, amount: 4917.00, note: '周定投' },
    { id: 'itx12', holdingId: 'h_nasdaq', date: '2026-10-20', time: '15:00', type: '买入', qty: 20000, price: 1.3478, fee: 15.00, amount: 26955.00, note: '底仓建仓' },
    { id: 'itx13', holdingId: 'h_hs300', date: '2026-11-15', time: '15:00', type: '买入', qty: 5200, price: 1.4400, fee: 4.20, amount: 7488.00, note: '指数定投' },
    { id: 'itx14', holdingId: 'h_btc', date: '2026-12-10', time: '11:00', type: '空投', qty: 0.001, price: 0, fee: 0, amount: 640.00, note: '活动返现折算' },
    { id: 'itx15', holdingId: 'h_btc', date: '2026-11-05', time: '18:10', type: '买入', qty: 0.035, price: 82400.00, fee: 12.00, amount: 20760.00, note: '现货加仓' }
  ];

  var BUDGETS = {
    total: 10000,
    categories: [
      { category: '餐饮', limit: 2800 },
      { category: '购物', limit: 1500 },
      { category: '交通', limit: 600 },
      { category: '居住', limit: 4200 },
      { category: '娱乐', limit: 900 }
    ]
  };

  var RECURRING = [
    { id: 'r1', title: '招商信用卡还款', type: 'transfer', amount: 4820.30, dueDays: 3, accountId: 'cmb_debit', toAccountId: 'cmb_credit', category: '还款', sub: '信用卡还款' },
    { id: 'r2', title: '公寓房租', type: 'expense', amount: 3600.00, dueDays: 5, accountId: 'cmb_debit', category: '居住', sub: '房租' },
    { id: 'r3', title: 'iCloud+ 2TB', type: 'expense', amount: 68.00, dueDays: 12, accountId: 'cmb_credit', category: '娱乐', sub: '订阅会员' },
    { id: 'r4', title: '月度工资', type: 'income', amount: 22000.00, dueDays: 19, accountId: 'cmb_debit', category: '收入', sub: '工资' }
  ];

  // 覆盖 2026-10 / 2026-11 / 2026-12 各周收支/转账流水（含完整周跨月演示数据）
  var TRANSACTIONS = [
    { id: 't1', date: '2026-12-26', time: '18:30', type: 'expense', amount: 86.00, category: '餐饮', sub: '晚餐', accountId: 'cmb_credit', note: '牛肉面+凉菜' },
    { id: 't2', date: '2026-12-26', time: '09:12', type: 'expense', amount: 28.00, category: '餐饮', sub: '咖啡奶茶', accountId: 'alipay', note: '瑞幸拿铁' },
    { id: 't3', date: '2026-12-25', time: '20:10', type: 'expense', amount: 320.00, category: '购物', sub: '日用百货', accountId: 'cmb_credit', note: '圣诞日用采购' },
    { id: 't4', date: '2026-12-25', time: '12:40', type: 'expense', amount: 45.00, category: '餐饮', sub: '午餐', accountId: 'wechat', note: '轻食沙拉' },
    { id: 't5', date: '2026-12-24', time: '19:45', type: 'expense', amount: 218.00, category: '娱乐', sub: '聚会', accountId: 'cmb_credit', note: '平安夜聚餐' },
    { id: 't6', date: '2026-12-23', time: '08:30', type: 'expense', amount: 62.00, category: '交通', sub: '打车', accountId: 'alipay', note: '早高峰快车' },
    { id: 't7', date: '2026-12-22', time: '15:00', type: 'income', amount: 185.60, category: '收入', sub: '理财分红', accountId: 'futu', note: 'AAPL 季度分红' },
    { id: 't8', date: '2026-12-21', time: '16:20', type: 'expense', amount: 899.00, category: '购物', sub: '数码配件', accountId: 'cmb_credit', note: '机械键盘' },
    { id: 't9', date: '2026-12-20', time: '11:05', type: 'expense', amount: 245.00, category: '居住', sub: '水电燃气', accountId: 'alipay', note: '冬季电费' },
    { id: 't10', date: '2026-12-18', time: '13:15', type: 'expense', amount: 48.00, category: '餐饮', sub: '午餐', accountId: 'wechat', note: '烧腊套餐' },
    { id: 't11', date: '2026-12-16', time: '21:30', type: 'expense', amount: 198.00, category: '娱乐', sub: '影音游戏', accountId: 'huabei', note: '年卡续费' },
    { id: 't12', date: '2026-12-15', time: '10:00', type: 'income', amount: 22000.00, category: '收入', sub: '工资', accountId: 'cmb_debit', note: '12月薪资到账' },
    { id: 't13', date: '2026-12-14', time: '19:00', type: 'expense', amount: 460.00, category: '购物', sub: '服饰', accountId: 'cmb_credit', note: '保暖外套' },
    { id: 't14', date: '2026-12-12', time: '09:00', type: 'expense', amount: 180.00, category: '交通', sub: '加油停车', accountId: 'cmb_debit', note: '月度停车卡' },
    { id: 't15', date: '2026-12-10', time: '12:20', type: 'expense', amount: 156.00, category: '餐饮', sub: '晚餐', accountId: 'alipay', note: '火锅' },
    { id: 't16', date: '2026-12-08', time: '08:00', type: 'income', amount: 2400.00, category: '收入', sub: '副业', accountId: 'alipay', note: '咨询结算' },
    { id: 't17', date: '2026-12-05', time: '10:30', type: 'expense', amount: 3600.00, category: '居住', sub: '房租', accountId: 'cmb_debit', note: '12月房租' },
    { id: 't18', date: '2026-12-03', time: '18:00', type: 'expense', amount: 540.00, category: '购物', sub: '日用百货', accountId: 'huabei', note: '囤货' },
    { id: 't19', date: '2026-12-01', time: '09:10', type: 'expense', amount: 120.00, category: '交通', sub: '地铁公交', accountId: 'wechat', note: '通勤充值' },
    // 11月
    { id: 't20', date: '2026-11-30', time: '19:15', type: 'expense', amount: 74.00, category: '餐饮', sub: '晚餐', accountId: 'wechat', note: '面馆加班餐' },
    { id: 't21', date: '2026-11-28', time: '19:40', type: 'expense', amount: 310.00, category: '餐饮', sub: '晚餐', accountId: 'cmb_credit', note: '朋友聚餐' },
    { id: 't22', date: '2026-11-25', time: '09:05', type: 'expense', amount: 36.00, category: '餐饮', sub: '咖啡奶茶', accountId: 'alipay', note: '手冲美式' },
    { id: 't23', date: '2026-11-22', time: '14:00', type: 'expense', amount: 680.00, category: '购物', sub: '数码配件', accountId: 'huabei', note: '蓝牙耳机' },
    { id: 't24', date: '2026-11-18', time: '18:20', type: 'expense', amount: 158.00, category: '交通', sub: '打车', accountId: 'alipay', note: '机场往返' },
    { id: 't25', date: '2026-11-15', time: '10:00', type: 'income', amount: 22000.00, category: '收入', sub: '工资', accountId: 'cmb_debit', note: '11月薪资' },
    { id: 't26', date: '2026-11-11', time: '22:10', type: 'expense', amount: 1280.00, category: '购物', sub: '服饰', accountId: 'cmb_credit', note: '双11采购' },
    { id: 't27', date: '2026-11-08', time: '12:00', type: 'expense', amount: 96.00, category: '娱乐', sub: '影音游戏', accountId: 'wechat', note: '电影票' },
    { id: 't28', date: '2026-11-05', time: '10:30', type: 'expense', amount: 3600.00, category: '居住', sub: '房租', accountId: 'cmb_debit', note: '11月房租' },
    { id: 't29', date: '2026-11-02', time: '09:30', type: 'expense', amount: 120.00, category: '交通', sub: '地铁公交', accountId: 'alipay', note: '通勤卡' },
    { id: 't30', date: '2026-11-01', time: '19:30', type: 'expense', amount: 188.00, category: '餐饮', sub: '晚餐', accountId: 'cmb_credit', note: '周末日料' },
    // 10月
    { id: 't31', date: '2026-10-31', time: '17:50', type: 'expense', amount: 142.00, category: '购物', sub: '日用百货', accountId: 'wechat', note: '超市采购' },
    { id: 't32', date: '2026-10-29', time: '12:10', type: 'expense', amount: 52.00, category: '餐饮', sub: '午餐', accountId: 'alipay', note: '盖浇饭' },
    { id: 't33', date: '2026-10-27', time: '20:00', type: 'expense', amount: 268.00, category: '娱乐', sub: '聚会', accountId: 'cmb_credit', note: '好友聚餐' },
    { id: 't34', date: '2026-10-26', time: '08:40', type: 'expense', amount: 18.00, category: '餐饮', sub: '早餐', accountId: 'wechat', note: '豆浆油条' },
    { id: 't35', date: '2026-10-20', time: '16:00', type: 'expense', amount: 230.00, category: '居住', sub: '水电燃气', accountId: 'alipay', note: '秋季电费' },
    { id: 't36', date: '2026-10-15', time: '10:00', type: 'income', amount: 22000.00, category: '收入', sub: '工资', accountId: 'cmb_debit', note: '10月薪资' },
    { id: 't37', date: '2026-10-10', time: '11:30', type: 'income', amount: 1800.00, category: '收入', sub: '副业', accountId: 'alipay', note: '设计稿尾款' },
    { id: 't38', date: '2026-10-05', time: '10:30', type: 'expense', amount: 3600.00, category: '居住', sub: '房租', accountId: 'cmb_debit', note: '10月房租' },
    { id: 't39', date: '2026-10-02', time: '14:20', type: 'expense', amount: 420.00, category: '购物', sub: '服饰', accountId: 'huabei', note: '秋装卫衣' }
  ];

  var AUTO_RULES = [
    { id: 'ar1', name: '微信支付扣款通知', channel: '通知栏', enabled: true, mode: '悬浮窗1秒确认' },
    { id: 'ar2', name: '支付宝动账页面识别', channel: '无障碍', enabled: true, mode: '悬浮窗1秒确认' },
    { id: 'ar3', name: '招行/云闪付短信通知', channel: '通知栏', enabled: true, mode: '悬浮窗1秒确认' },
    { id: 'ar4', name: '美团外卖小额白名单', channel: '通知栏', enabled: false, mode: '静默直写' }
  ];

  // 生成 2026-10-01 ~ 2026-12-26 全部日快照、每日投资盈亏、单标日线、单账户日线
  function buildSeries() {
    var rand = seeded(20261226);
    var cash = 92000, invest = 398000, debt = 6400;
    var snapshots = {};
    var investDaily = {};
    var holdingDaily = {};
    var accountDaily = {};
    HOLDINGS.forEach(function (h) { holdingDaily[h.id] = {}; });
    ACCOUNTS.forEach(function (a) { accountDaily[a.id] = {}; });

    var months = [{ y: 2026, m: 10, end: 31 }, { y: 2026, m: 11, end: 30 }, { y: 2026, m: 12, end: 26 }];
    var prevNw = r2(cash + invest - debt);
    var runBalances = {};
    ACCOUNTS.forEach(function (a) { runBalances[a.id] = a.balance; });

    // 先按真实日期列表正序生成 snapshots 与 investDaily
    var allDates = [];
    months.forEach(function (info) {
      for (var d = 1; d <= info.end; d++) {
        allDates.push({ ds: info.y + '-' + pad2(info.m) + '-' + pad2(d), y: info.y, m: info.m, d: d });
      }
    });

    allDates.forEach(function (item) {
      var ds = item.ds;
      var dow = new Date(item.y, item.m - 1, item.d).getDay();
      var isWeekend = dow === 0 || dow === 6;

      var a = isWeekend ? 0 : r2((rand() - 0.44) * 1600);
      var us = isWeekend ? 0 : r2((rand() - 0.42) * 3000);
      var qdii = isWeekend ? 0 : r2((rand() - 0.43) * 1000);
      var cryptoSpot = r2((rand() - 0.46) * 1500);
      var cryptoFutures = r2((rand() - 0.47) * 850);
      var nonTrading = isWeekend && Math.abs(cryptoSpot) < 90 && Math.abs(cryptoFutures) < 60;
      if (nonTrading) { cryptoSpot = 0; cryptoFutures = 0; }
      var dayInvTotal = r2(a + us + qdii + cryptoSpot + cryptoFutures);

      var exp = 0, inc = 0;
      TRANSACTIONS.forEach(function (t) {
        if (t.date === ds) {
          if (t.type === 'expense') exp = r2(exp + t.amount);
          if (t.type === 'income') inc = r2(inc + t.amount);
        }
      });

      cash = r2(cash + inc - exp);
      invest = r2(invest + dayInvTotal);
      var nw = r2(cash + invest - debt);
      var delta = r2(nw - prevNw);
      prevNw = nw;

      snapshots[ds] = { date: ds, netWorth: nw, delta: delta, cash: cash, invest: invest, debt: debt, investPnl: dayInvTotal, expense: exp, income: inc };
      investDaily[ds] = { date: ds, total: dayInvTotal, a: a, us: us, qdii: qdii, cryptoSpot: cryptoSpot, cryptoFutures: cryptoFutures, isWeekend: isWeekend, cryptoOnlyWeekend: isWeekend && !nonTrading, nonTrading: nonTrading };

      // 单标的每日盈亏与价格
      HOLDINGS.forEach(function (h) {
        var wkndSkip = isWeekend && h.category !== 'crypto';
        var pnl = wkndSkip ? 0 : r2((rand() - 0.44) * Math.max(180, h.valueCny * 0.018));
        var pct = wkndSkip ? 0 : r2((pnl / Math.max(1, h.valueCny)) * 100);
        holdingDaily[h.id][ds] = { date: ds, val: pnl, pct: pct, nonTrading: wkndSkip, price: 0 };
      });
    });

    // 从今天反推各标的每日收盘价序列，确保最后一天严格等于当前 price
    HOLDINGS.forEach(function (h) {
      var p = h.price;
      for (var i = allDates.length - 1; i >= 0; i--) {
        var row = holdingDaily[h.id][allDates[i].ds];
        row.price = r2(p);
        if (!row.nonTrading) p = Math.max(h.price * 0.65, p / (1 + row.pct / 100));
      }
      // 同步最后一天的今日/昨日收益口径
      var lastD = holdingDaily[h.id][allDates[allDates.length - 1].ds];
      var prevD = holdingDaily[h.id][allDates[allDates.length - 2].ds];
      lastD.val = h.dayPnl; lastD.pct = h.dayPct;
      prevD.val = h.yesterdayPnl; prevD.pct = h.yesterdayPct;
    });

    // 对齐最新一天资产快照口径
    var lastSnap = snapshots[TODAY];
    var cashSum = r2(ACCOUNTS.filter(function (x) { return !x.archived && x.group === 'cash'; }).reduce(function (s, x) { return s + x.balance; }, 0));
    var debtSum = r2(ACCOUNTS.filter(function (x) { return !x.archived && x.group === 'credit'; }).reduce(function (s, x) { return s + Math.abs(x.balance); }, 0));
    var invSum = r2(HOLDINGS.reduce(function (s, h) { return s + h.valueCny; }, 0) + FUTURES.netEquityCny);
    var offC = r2(cashSum - lastSnap.cash), offI = r2(invSum - lastSnap.invest), offD = r2(debtSum - lastSnap.debt);
    var keys = allDates.map(function (x) { return x.ds; });
    keys.forEach(function (k) {
      var s = snapshots[k];
      s.cash = r2(s.cash + offC); s.invest = r2(s.invest + offI); s.debt = r2(s.debt + offD);
      s.netWorth = r2(s.cash + s.invest - s.debt);
    });
    for (var j = 1; j < keys.length; j++) {
      snapshots[keys[j]].delta = r2(snapshots[keys[j]].netWorth - snapshots[keys[j - 1]].netWorth);
    }

    // 反推单账户每日余额与流入/流出/净变动
    ACCOUNTS.forEach(function (acc) {
      var curBal = acc.balance;
      for (var i = allDates.length - 1; i >= 0; i--) {
        var ds = allDates[i].ds;
        var inflow = 0, outflow = 0;
        if (acc.group === 'invest') {
          var invDelta = r2(HOLDINGS.filter(function (h) { return h.accountId === acc.id; }).reduce(function (s, h) { return s + holdingDaily[h.id][ds].val; }, 0));
          if (acc.id === 'binance') invDelta = r2(invDelta + investDaily[ds].cryptoFutures);
          if (invDelta > 0) inflow = invDelta; else outflow = Math.abs(invDelta);
        }
        TRANSACTIONS.forEach(function (t) {
          if (t.date === ds && t.accountId === acc.id) {
            if (t.type === 'income') inflow = r2(inflow + t.amount);
            if (t.type === 'expense') outflow = r2(outflow + t.amount);
          }
        });
        var net = r2(inflow - outflow);
        accountDaily[acc.id][ds] = { date: ds, balance: r2(curBal), inflow: inflow, outflow: outflow, net: net };
        curBal = r2(curBal - net);
      }
    });

    return { snapshots: snapshots, investDaily: investDaily, holdingDaily: holdingDaily, accountDaily: accountDaily };
  }

  var built = buildSeries();

  P.DATA = {
    today: TODAY,
    minDate: MIN_DATE,
    categories: CATEGORIES,
    accounts: ACCOUNTS,
    holdings: HOLDINGS,
    futures: FUTURES,
    investTxs: INVEST_TXS,
    budgets: BUDGETS,
    recurring: RECURRING,
    transactions: TRANSACTIONS,
    autoRules: AUTO_RULES,
    snapshots: built.snapshots,
    investDaily: built.investDaily,
    holdingDaily: built.holdingDaily,
    accountDaily: built.accountDaily
  };
})(window.OLProto);
