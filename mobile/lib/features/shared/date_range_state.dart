import 'package:material_ui/material_ui.dart';

/// 日期范围快捷预设（含按周/按月/按年/自定义与全部，兼容统计页与账本/账户详情）。
enum DateRangePreset {
  all('全部'),
  today('当日'),
  yesterday('昨日'),
  week('按周'),
  thisMonth('本月'),
  lastMonth('上月'),
  year('按年'),
  custom('自定义');

  const DateRangePreset(this.label);

  final String label;

  /// 账本与账户详情默认预设。
  static const List<DateRangePreset> defaultPresets = <DateRangePreset>[
    thisMonth,
    lastMonth,
    custom,
  ];

  /// 总览 / 投资 / 收支统计页完整预设。
  static const List<DateRangePreset> statsPresets = <DateRangePreset>[
    all,
    today,
    yesterday,
    thisMonth,
    lastMonth,
    custom,
  ];
}

/// 统计与账本通用的日期范围及日历当前月份状态。
@immutable
class DateRangeFilter {
  const DateRangeFilter({
    required this.preset,
    required this.start,
    required this.end,
    required this.calendarYear,
    required this.calendarMonth,
  });

  final DateRangePreset preset;
  final DateTime start;
  final DateTime end;
  final int calendarYear;
  final int calendarMonth;

  /// 默认本月：当月 1 日至今天。
  factory DateRangeFilter.forCurrentMonth([DateTime? now]) {
    final today = dateOnly(now ?? DateTime.now());
    return DateRangeFilter(
      preset: DateRangePreset.thisMonth,
      start: DateTime(today.year, today.month, 1),
      end: today,
      calendarYear: today.year,
      calendarMonth: today.month,
    );
  }

  /// 按指定自然月构建范围；若为当前自然月且传入 [today]，则截断结束日为 [today]。
  factory DateRangeFilter.forMonth(
    int year,
    int month, {
    DateTime? today,
  }) {
    final refToday = dateOnly(today ?? DateTime.now());
    final monthStart = DateTime(year, month, 1);
    final monthEnd = DateTime(year, month + 1, 0);
    final lastMonthDate = DateTime(refToday.year, refToday.month - 1, 1);

    final isCurrentMonth =
        monthStart.year == refToday.year && monthStart.month == refToday.month;
    final isLastMonth = monthStart.year == lastMonthDate.year &&
        monthStart.month == lastMonthDate.month;
    final clampedEnd =
        isCurrentMonth && monthEnd.isAfter(refToday) ? refToday : monthEnd;

    final preset = isCurrentMonth
        ? DateRangePreset.thisMonth
        : isLastMonth
            ? DateRangePreset.lastMonth
            : DateRangePreset.custom;

    return DateRangeFilter(
      preset: preset,
      start: monthStart,
      end: clampedEnd,
      calendarYear: monthStart.year,
      calendarMonth: monthStart.month,
    );
  }

  /// 按自然周（周一至周日）构建范围；若周一不晚于 [today] 且周日超过 [today]，结束日截断至 [today]。
  factory DateRangeFilter.forWeek(
    DateTime anchor, {
    DateTime? today,
  }) {
    final refToday = dateOnly(today ?? DateTime.now());
    final monday = weekStartMonday(anchor);
    final sunday = weekEndSunday(anchor);
    final clampedEnd = !monday.isAfter(refToday) && sunday.isAfter(refToday)
        ? refToday
        : sunday;
    return DateRangeFilter(
      preset: DateRangePreset.week,
      start: monday,
      end: clampedEnd,
      calendarYear: clampedEnd.year,
      calendarMonth: clampedEnd.month,
    );
  }

  /// 按自然年构建范围；若为当年则自动截断结束日至 [today]。
  factory DateRangeFilter.forYear(
    int year, {
    DateTime? today,
  }) {
    final refToday = dateOnly(today ?? DateTime.now());
    final start = DateTime(year, 1, 1);
    final rawEnd = DateTime(year, 12, 31);
    final clampedEnd =
        year == refToday.year && rawEnd.isAfter(refToday) ? refToday : rawEnd;
    return DateRangeFilter(
      preset: DateRangePreset.year,
      start: start,
      end: clampedEnd,
      calendarYear: clampedEnd.year,
      calendarMonth: clampedEnd.month,
    );
  }

  bool get isAll => preset == DateRangePreset.all;
  String get startYmd => formatYmd(start);
  String get endYmd => formatYmd(end);

  /// 判定当前区间是否为完整单一自然月（兼容历史月份 preset 为 custom 的情形）。
  bool get isSingleFullMonth {
    if (preset == DateRangePreset.thisMonth ||
        preset == DateRangePreset.lastMonth) {
      return true;
    }
    return start.year == end.year &&
        start.month == end.month &&
        start.day == 1 &&
        end.day == DateTime(start.year, start.month + 1, 0).day;
  }

  /// 缓存与请求监听键：全部模式固定为 `all`，避免切月引发重复网络请求。
  String get queryKey => isAll ? 'all' : '$startYmd:$endYmd';

  String get rangeLabel {
    if (isAll) return '全部历史';
    if (start == end) return formatMd(start);
    return '${formatMd(start)}~${formatMd(end)}';
  }

  /// 统计页时钟时间栏使用的完整点号日期区间文案（如 `2026.12.01-2026.12.28`）。
  String get fullRangeLabel {
    if (isAll) return '全部历史';
    if (start == end) return formatDotYmd(start);
    return '${formatDotYmd(start)}-${formatDotYmd(end)}';
  }

  /// 当前范围所属维度短徽标（供统计页时钟时间栏左侧展示）。
  String get modeBadge {
    if (preset == DateRangePreset.all) return '全部';
    if (preset == DateRangePreset.today) return '当日';
    if (preset == DateRangePreset.yesterday) return '昨日';
    if (preset == DateRangePreset.week) return '按周';
    if (isSingleFullMonth) return '按月';
    if (preset == DateRangePreset.year) return '按年';
    return '自定义';
  }

  DateRangeFilter copyWith({
    DateRangePreset? preset,
    DateTime? start,
    DateTime? end,
    int? calendarYear,
    int? calendarMonth,
  }) {
    return DateRangeFilter(
      preset: preset ?? this.preset,
      start: start != null ? dateOnly(start) : this.start,
      end: end != null ? dateOnly(end) : this.end,
      calendarYear: calendarYear ?? this.calendarYear,
      calendarMonth: calendarMonth ?? this.calendarMonth,
    );
  }

  /// 切换快捷预设；选择 [DateRangePreset.custom] 时保留当前区间待用户编辑。
  DateRangeFilter withPreset(DateRangePreset nextPreset, {DateTime? now}) {
    final today = dateOnly(now ?? DateTime.now());
    switch (nextPreset) {
      case DateRangePreset.all:
        return DateRangeFilter(
          preset: DateRangePreset.all,
          start: DateTime(2020, 1, 1),
          end: today,
          calendarYear: today.year,
          calendarMonth: today.month,
        );
      case DateRangePreset.today:
        return DateRangeFilter(
          preset: DateRangePreset.today,
          start: today,
          end: today,
          calendarYear: today.year,
          calendarMonth: today.month,
        );
      case DateRangePreset.yesterday:
        final y = DateTime(today.year, today.month, today.day - 1);
        return DateRangeFilter(
          preset: DateRangePreset.yesterday,
          start: y,
          end: y,
          calendarYear: y.year,
          calendarMonth: y.month,
        );
      case DateRangePreset.week:
        return DateRangeFilter.forWeek(today, today: today);
      case DateRangePreset.thisMonth:
        return DateRangeFilter.forCurrentMonth(today);
      case DateRangePreset.lastMonth:
        final prev = DateTime(today.year, today.month - 1, 1);
        return DateRangeFilter.forMonth(prev.year, prev.month, today: today);
      case DateRangePreset.year:
        return DateRangeFilter.forYear(today.year, today: today);
      case DateRangePreset.custom:
        return copyWith(preset: DateRangePreset.custom);
    }
  }

  /// 相对当前日历月份平移 [delta] 个月；全部模式下仅切换日历视图月份不改变数据范围。
  DateRangeFilter shiftMonth(int delta, {DateTime? today}) {
    final target = DateTime(calendarYear, calendarMonth + delta, 1);
    if (isAll) {
      return copyWith(
        calendarYear: target.year,
        calendarMonth: target.month,
      );
    }
    return DateRangeFilter.forMonth(target.year, target.month, today: today);
  }

  /// 设置自定义起止日期（若起止颠倒会自动交换），日历定位至结束日所在月。
  DateRangeFilter withCustom(DateTime start, DateTime end) {
    var normStart = dateOnly(start);
    var normEnd = dateOnly(end);
    if (normStart.isAfter(normEnd)) {
      final tmp = normStart;
      normStart = normEnd;
      normEnd = tmp;
    }
    return DateRangeFilter(
      preset: DateRangePreset.custom,
      start: normStart,
      end: normEnd,
      calendarYear: normEnd.year,
      calendarMonth: normEnd.month,
    );
  }

  /// 返回区间 `[start .. end]` 内的全部日期（升序，无时分秒）。
  List<DateTime> daysInRange() {
    final result = <DateTime>[];
    var cursor = dateOnly(start);
    final limit = dateOnly(end);
    while (!cursor.isAfter(limit)) {
      result.add(cursor);
      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }
    return result;
  }

  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static String formatYmd(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// 输出点号分隔的完整年月日（如 `2026.12.01`）。
  static String formatDotYmd(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y.$m.$d';
  }

  static String formatMd(DateTime date) {
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$m-$d';
  }

  static DateTime weekStartMonday(DateTime date) {
    final d = dateOnly(date);
    final offset = d.weekday - DateTime.monday;
    return DateTime(d.year, d.month, d.day - offset);
  }

  static DateTime weekEndSunday(DateTime date) {
    final start = weekStartMonday(date);
    return DateTime(start.year, start.month, start.day + 6);
  }

  static String weekdayZh(DateTime date) {
    const names = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
    return names[(date.weekday - 1).clamp(0, 6)];
  }

  @override
  bool operator ==(Object other) =>
      other is DateRangeFilter &&
      other.preset == preset &&
      other.start == start &&
      other.end == end &&
      other.calendarYear == calendarYear &&
      other.calendarMonth == calendarMonth;

  @override
  int get hashCode =>
      Object.hash(preset, start, end, calendarYear, calendarMonth);
}
