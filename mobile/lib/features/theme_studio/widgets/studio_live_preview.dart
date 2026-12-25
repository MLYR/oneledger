import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ui/brand/oneledger_brand_mark.dart';
import '../../../ui/core/floating_dock.dart';
import '../../../ui/glass/optical_glass_host.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_tokens.dart';

/// 外观与材质页顶部固定实时预览：OneLedger 资产卡 + 真实滑动折射底栏。
class StudioLivePreview extends StatefulWidget {
  const StudioLivePreview({
    super.key,
    required this.backdropMode,
    required this.wallpaperBlurSigma,
    required this.glassTier,
    required this.gpuRefractionEnabled,
    this.capped = false,
  });

  final OpticalBackdropMode backdropMode;
  final double wallpaperBlurSigma;
  final OpticalGlassTier glassTier;
  final bool gpuRefractionEnabled;
  final bool capped;

  @override
  State<StudioLivePreview> createState() => _StudioLivePreviewState();
}

class _StudioLivePreviewState extends State<StudioLivePreview> {
  int _previewTab = 0;
  late OpticalGlassHostController _sample = OpticalGlassHostController(
    requestedTier: widget.glassTier,
    initialFrameBudgetDowngraded: widget.capped,
  );

  @override
  void didUpdateWidget(StudioLivePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.glassTier != widget.glassTier ||
        oldWidget.capped != widget.capped) {
      final prev = _sample;
      _sample = OpticalGlassHostController(
        requestedTier: widget.glassTier,
        initialFrameBudgetDowngraded: widget.capped,
      );
      prev.dispose();
    }
  }

  @override
  void dispose() {
    _sample.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final supportingInk = OpticalSurfaceCard.inkOnCard(
      context,
      theme.textDim,
      hero: true,
    );

    return ClipRRect(
      key: const ValueKey('studio_live_preview'),
      borderRadius: BorderRadius.circular(theme.cardCornerRadius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: widget.glassTier == OpticalGlassTier.solid
              ? null
              : Border.all(color: theme.rimBorder),
          borderRadius: BorderRadius.circular(theme.cardCornerRadius),
        ),
        child: OpticalGlassHost(
          controller: _sample,
          autoAttachFrameMetrics: false,
          reduceTransparency: OpticalTheme.plainSurfacesOf(context),
          sizeToOverlay: true,
          backdrop: OneLedgerBackdrop(
            mode: widget.backdropMode,
            wallpaperBlurSigma: widget.wallpaperBlurSigma,
          ),
          overlay: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                OpticalSurfaceCard(
                  emphasized: true,
                  heroHighlight: true,
                  hasBackdropArtwork:
                      widget.backdropMode == OpticalBackdropMode.wallpaper,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const OneLedgerBrandMark(size: 26),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'OneLedger · 总净资产',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(color: supportingInk),
                            ),
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color:
                                  theme.finance.pnlUp.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              child: Text(
                                '+2.48%',
                                style: theme.monoStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: theme.finance.pnlUp,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '¥ 428,650.80',
                        style: theme.monoStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: theme.text,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _PreviewMetricChip(
                            icon: LucideIcons.checkCircle2,
                            label: '昨日 +¥1,284.50',
                            color: theme.finance.pnlUp,
                          ),
                          _PreviewMetricChip(
                            icon: LucideIcons.sparkles,
                            label: '今日估 +¥642.20',
                            color: theme.finance.warning,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                FloatingGlassDock(
                  currentIndex: _previewTab,
                  onSelectTab: (idx) => setState(() => _previewTab = idx),
                  onQuickEntryTap: () {},
                  tierOverride: widget.glassTier,
                  gpuRefractionEnabled: widget.gpuRefractionEnabled,
                  embedded: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewMetricChip extends StatelessWidget {
  const _PreviewMetricChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.grip,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.monoStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: theme.gripInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
