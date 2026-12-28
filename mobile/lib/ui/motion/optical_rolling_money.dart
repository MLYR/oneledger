// 金融核心金额平滑滚动组件（全站唯一高光微动效，严格使用 Decimal + BigInt 零 double 运算）。
import 'package:decimal/decimal.dart';
import 'package:flutter/widgets.dart';

import '../../core/money/money_utils.dart';
import 'motion_tokens.dart';

/// 核心财务金额平滑滚动文本（仅在数值真实变更时平滑插值，首次渲染直出绝不播入场秀）。
///
/// 精度与隐私红线：
/// - 插值全程以 `BigInt` 缩放整数分计算，零 `double` 财务累加；末帧严格输出原始 [amount]；
/// - [privacyMode] 开启时立即停止动画并直出 `****`，绝不在切隐私模式时泄露中间金额；
/// - 开启“减少动效”或系统禁用动画时立即跳至终值。
class OpticalRollingMoney extends StatefulWidget {
  const OpticalRollingMoney({
    super.key,
    required this.amount,
    required this.style,
    this.currency = 'CNY',
    this.fractionDigits = 2,
    this.showPlus = false,
    this.privacyMode = false,
    this.prefix = '',
    this.suffix = '',
    this.maxLines = 1,
    this.overflow,
    this.textAlign,
  });

  final Decimal amount;
  final TextStyle style;
  final String currency;
  final int fractionDigits;
  final bool showPlus;
  final bool privacyMode;
  final String prefix;
  final String suffix;
  final int maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  State<OpticalRollingMoney> createState() => _OpticalRollingMoneyState();
}

class _OpticalRollingMoneyState extends State<OpticalRollingMoney>
    with SingleTickerProviderStateMixin {
  static final BigInt _precisionDenominator = BigInt.from(10000);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: OpticalMotion.rolling,
  );
  late final Animation<double> _curved = CurvedAnimation(
    parent: _controller,
    curve: OpticalMotion.enterCurve,
  );

  late Decimal _fromAmount;
  late Decimal _toAmount;
  bool _animating = false;

  @override
  void initState() {
    super.initState();
    // 必须在 initState 显式捕获初始金额，避免 Dart late 字段懒求值在首次 didUpdateWidget 读到新值。
    _fromAmount = widget.amount;
    _toAmount = widget.amount;
    _controller.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    // 仅响应正向完成态：`forward(from: 0.0)` 会先同步触发 dismissed，绝不能据此提前结束动画。
    if (status == AnimationStatus.completed && _animating) {
      setState(() {
        _animating = false;
        _fromAmount = _toAmount;
      });
    }
  }

  @override
  void didUpdateWidget(covariant OpticalRollingMoney oldWidget) {
    super.didUpdateWidget(oldWidget);

    // 隐私模式开启、币种/小数位变更时立刻归位，防止泄露历史值或跨币种错误插值。
    if (widget.privacyMode ||
        oldWidget.privacyMode != widget.privacyMode ||
        oldWidget.currency != widget.currency ||
        oldWidget.fractionDigits != widget.fractionDigits) {
      _stopToTarget();
      return;
    }

    if (widget.amount == _toAmount) return;

    final duration = OpticalMotion.resolveRolling(context);
    if (duration == Duration.zero) {
      _stopToTarget();
      return;
    }

    // 若上一段滚动尚未结束，从当前展示值无缝衔接，避免打断时回跳。
    _fromAmount = _animating ? _interpolatedAmount(_curved.value) : _toAmount;
    _toAmount = widget.amount;
    _controller.duration = duration;
    _animating = true;
    _controller.forward(from: 0.0);
  }

  void _stopToTarget() {
    _controller.stop();
    _controller.value = 1.0;
    _fromAmount = widget.amount;
    _toAmount = widget.amount;
    _animating = false;
  }

  /// 将 Decimal 缩放为对应小数位的精确 BigInt（例如 2 位小数即整数分）。
  static BigInt _toScaledInt(Decimal value, int digits) {
    final factor = _pow10(digits);
    final scaled = MoneyUtils.roundHalfUp(value * factor, 0);
    return scaled.toBigInt();
  }

  static Decimal _pow10(int digits) {
    if (digits <= 0) return Decimal.one;
    return Decimal.parse('1${'0' * digits}');
  }

  Decimal _interpolatedAmount(double progress) {
    if (progress <= 0.0) return _fromAmount;
    if (progress >= 1.0) return _toAmount;

    final digits = widget.fractionDigits.clamp(0, 6);
    final startScaled = _toScaledInt(_fromAmount, digits);
    final endScaled = _toScaledInt(_toAmount, digits);
    final diff = endScaled - startScaled;
    if (diff == BigInt.zero) return _toAmount;

    // 仅将动画进度 t 离散为万分位整数，随后全部在 BigInt 域内运算，杜绝浮点误差。
    final permille = BigInt.from((progress * 10000).round().clamp(0, 10000));
    final currentScaled = startScaled + (diff * permille) ~/ _precisionDenominator;
    if (digits == 0) {
      return Decimal.fromBigInt(currentScaled);
    }
    return (Decimal.fromBigInt(currentScaled) / _pow10(digits)).toDecimal();
  }

  String _formatText(Decimal value) {
    if (widget.privacyMode) {
      return '${widget.prefix}****${widget.suffix}';
    }
    final formatted = MoneyUtils.formatCurrency(
      value,
      currency: widget.currency,
      fractionDigits: widget.fractionDigits,
      showPlus: widget.showPlus,
      privacyMode: false,
    );
    return '${widget.prefix}$formatted${widget.suffix}';
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.privacyMode || !_animating) {
      return Text(
        _formatText(widget.amount),
        maxLines: widget.maxLines,
        overflow: widget.overflow,
        textAlign: widget.textAlign,
        style: widget.style,
      );
    }

    return AnimatedBuilder(
      animation: _curved,
      builder: (context, _) {
        final display = _interpolatedAmount(_curved.value);
        return Text(
          _formatText(display),
          maxLines: widget.maxLines,
          overflow: widget.overflow,
          textAlign: widget.textAlign,
          style: widget.style,
        );
      },
    );
  }
}
