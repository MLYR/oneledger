part of 'optical_state_widgets.dart';

/// 骨架屏结构预设。
enum OpticalSkeletonPreset {
  homeOverview,
  analyticsPage,
  heroAndList,
  listPage,
  detailPage,
  inlineCard,
}

/// 光学玻璃骨架占位（遵循 `OpticalTheme.motionOff`：开启减弱动效时零动画帧）。
class OpticalSkeletonView extends StatefulWidget {
  const OpticalSkeletonView({
    super.key,
    required this.preset,
    this.caption,
  });

  final OpticalSkeletonPreset preset;
  final String? caption;

  @override
  State<OpticalSkeletonView> createState() => _OpticalSkeletonViewState();
}

class _OpticalSkeletonViewState extends State<OpticalSkeletonView>
    with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = OpticalTheme.motionOff(context);
    if (still) {
      _ctrl?.dispose();
      _ctrl = null;
    } else {
      _ctrl ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1100),
      )..repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final barColor =
        theme.surfaceRaised.withValues(alpha: theme.isDark ? 0.72 : 0.92);
    final body = switch (widget.preset) {
      OpticalSkeletonPreset.homeOverview => _homeLayout(barColor),
      OpticalSkeletonPreset.analyticsPage => _analyticsLayout(barColor),
      OpticalSkeletonPreset.heroAndList => _heroAndListLayout(barColor),
      OpticalSkeletonPreset.listPage => _rowsCard(barColor, count: 4),
      OpticalSkeletonPreset.detailPage => _detailLayout(barColor),
      OpticalSkeletonPreset.inlineCard => _inlineLayout(barColor),
    };

    final wrapped = widget.caption != null && widget.caption!.isNotEmpty
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              body,
              const SizedBox(height: 8),
              Center(
                child: Text(
                  widget.caption!,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: OpticalSurfaceCard.inkOnPlane(context, theme.textDim),
                  ),
                ),
              ),
            ],
          )
        : body;

    if (_ctrl == null) return wrapped;
    final animation = Tween<double>(begin: 0.42, end: 0.88).animate(
      CurvedAnimation(parent: _ctrl!, curve: Curves.easeInOut),
    );
    return FadeTransition(opacity: animation, child: wrapped);
  }

  Widget _bar(
    Color color, {
    double height = 12,
    double widthFactor = 1,
    double radius = 6,
  }) {
    return FractionallySizedBox(
      widthFactor: widthFactor,
      alignment: Alignment.centerLeft,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }

  Widget _homeLayout(Color c) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OpticalSurfaceCard(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _bar(c, height: 11, widthFactor: 0.28),
                const SizedBox(height: 10),
                _bar(c, height: 30, widthFactor: 0.56, radius: 8),
                const SizedBox(height: 12),
                _bar(c, height: 12, widthFactor: 0.82),
                const SizedBox(height: 8),
                _bar(c, height: 12, widthFactor: 0.72),
                const SizedBox(height: 14),
                _bar(c, height: 64, radius: 10),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _kpiBox(c)),
              const SizedBox(width: 8),
              Expanded(child: _kpiBox(c)),
            ],
          ),
          const SizedBox(height: 12),
          _rowsCard(c, count: 3),
        ],
      );

  Widget _analyticsLayout(Color c) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _kpiBox(c)),
              const SizedBox(width: 8),
              Expanded(child: _kpiBox(c)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _kpiBox(c)),
              const SizedBox(width: 8),
              Expanded(child: _kpiBox(c)),
            ],
          ),
          const SizedBox(height: 12),
          _inlineLayout(c),
        ],
      );

  Widget _heroAndListLayout(Color c) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OpticalSurfaceCard(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _bar(c, height: 12, widthFactor: 0.30),
                const SizedBox(height: 10),
                _bar(c, height: 26, widthFactor: 0.52, radius: 8),
                const SizedBox(height: 14),
                _bar(c, height: 14, widthFactor: 0.92),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _rowsCard(c, count: 4),
        ],
      );

  Widget _detailLayout(Color c) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heroAndListLayout(c),
          const SizedBox(height: 12),
          _inlineLayout(c),
        ],
      );

  Widget _inlineLayout(Color c) => OpticalSurfaceCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _bar(c, height: 14, widthFactor: 0.36),
            const SizedBox(height: 12),
            _bar(c, height: 128, radius: 12),
          ],
        ),
      );

  Widget _kpiBox(Color c) => OpticalSurfaceCard(
        flat: true,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _bar(c, height: 10, widthFactor: 0.45),
            const SizedBox(height: 8),
            _bar(c, height: 18, widthFactor: 0.78),
          ],
        ),
      );

  Widget _rowsCard(Color c, {required int count}) => OpticalSurfaceCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            for (var i = 0; i < count; i++) ...[
              if (i > 0) const SizedBox(height: 14),
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: c,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _bar(c, height: 12, widthFactor: 0.62),
                        const SizedBox(height: 6),
                        _bar(c, height: 10, widthFactor: 0.38),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(width: 60, child: _bar(c, height: 13)),
                ],
              ),
            ],
          ],
        ),
      );
}
