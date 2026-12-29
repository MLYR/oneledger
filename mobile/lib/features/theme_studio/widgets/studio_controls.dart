import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import '../../../ui/buttons/optical_button.dart';
import '../../../ui/glass/prism_controls.dart';
import '../../../ui/surfaces/optical_surface_card.dart';
import '../../../ui/theme/optical_tokens.dart';

class StudioLabel extends StatelessWidget {
  const StudioLabel(this.text, {super.key, this.style});

  final String text;
  final TextStyle? Function(TextTheme)? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Text(
      text,
      style: style?.call(theme) ?? theme.bodyMedium,
    );
  }
}

class StudioSectionHeading extends StatelessWidget {
  const StudioSectionHeading({
    super.key,
    required this.title,
    this.trailing,
  });

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final ink = OpticalSurfaceCard.inkOnPlane(context, theme.textDim);
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: OpticalSurfaceCard.inkOnPlane(context, theme.text),
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: ink),
          ),
      ],
    );
  }
}

class StudioToggleRow extends StatelessWidget {
  const StudioToggleRow({
    super.key,
    required this.switchKey,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final Key switchKey;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: theme.text,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: theme.textDim),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            height: 48,
            child: prism.Switch(
              key: switchKey,
              value: value,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class PaletteStripBar extends StatelessWidget {
  const PaletteStripBar({super.key, required this.colors});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        height: 16,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final c in colors)
              Expanded(
                child: ColoredBox(color: c, child: const SizedBox.expand()),
              ),
          ],
        ),
      ),
    );
  }
}

class ImportThemeJsonDialog extends StatefulWidget {
  const ImportThemeJsonDialog({super.key});

  @override
  State<ImportThemeJsonDialog> createState() => _ImportThemeJsonDialogState();
}

class _ImportThemeJsonDialogState extends State<ImportThemeJsonDialog> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: OpticalSurfaceCard(
          heroHighlight: true,
          emphasized: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '导入主题 JSON',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: theme.text,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 10),
              prism.TextField(
                controller: _ctrl,
                maxLines: 6,
                style: TextStyle(
                  color: theme.text,
                  fontFamily: 'JetBrains Mono',
                  fontSize: 12,
                ),
                decoration: prism.InputDecoration(
                  hintText: '粘贴导出的 OneLedger 主题 JSON...',
                  hintStyle: TextStyle(color: theme.textDim),
                  filled: true,
                  fillColor: theme.surfaceRaised,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OpticalButton(
                    label: '取消',
                    variant: OpticalButtonVariant.ghost,
                    size: OpticalButtonSize.md,
                    muted: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  OpticalButton(
                    label: '导入',
                    variant: OpticalButtonVariant.primary,
                    size: OpticalButtonSize.md,
                    onPressed: () => Navigator.of(context).pop(_ctrl.text),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 带局部预览草稿与 +/- 步进按钮的光学滑动条。
class StudioSlider extends StatefulWidget {
  const StudioSlider({
    super.key,
    required this.label,
    required this.decrease,
    required this.increase,
    required this.sliderKey,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.buttonStep,
    required this.format,
    required this.onCommit,
    this.semanticLabel,
  });

  final String label, decrease, increase;
  final String? semanticLabel;
  final Key sliderKey;
  final double value, min, max, buttonStep;
  final int divisions;
  final String Function(double) format;
  final Future<void> Function(double) onCommit;

  @override
  State<StudioSlider> createState() => _StudioSliderState();
}

class _StudioSliderState extends State<StudioSlider> {
  double? _draft;

  double get _current => (_draft ?? widget.value).clamp(widget.min, widget.max);

  void _commit(double next) {
    final clamped = next.clamp(widget.min, widget.max);
    setState(() => _draft = clamped);
    unawaited(widget.onCommit(clamped));
  }

  @override
  void didUpdateWidget(StudioSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _draft = null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final valueText = widget.format(_current);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: theme.text,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
            Text(
              valueText,
              style: theme.monoStyle(
                fontSize: 12.5,
                color: theme.primaryOnSurface,
              ),
            ),
          ],
        ),
        Row(
          children: [
            GlassStepButton(
              tooltip: widget.decrease,
              onPressed: _current <= widget.min
                  ? null
                  : () => _commit(_current - widget.buttonStep),
              icon: const Icon(LucideIcons.minus, size: 18),
            ),
            Expanded(
              child: Semantics(
                label: widget.semanticLabel ?? widget.label,
                child: IntensitySlider(
                  sliderKey: widget.sliderKey,
                  value: _current,
                  min: widget.min,
                  max: widget.max,
                  divisions: widget.divisions,
                  label: valueText,
                  onChanged: (v) => setState(() => _draft = v),
                  onChangeEnd: _commit,
                ),
              ),
            ),
            GlassStepButton(
              tooltip: widget.increase,
              onPressed: _current >= widget.max
                  ? null
                  : () => _commit(_current + widget.buttonStep),
              icon: const Icon(LucideIcons.plus, size: 18),
            ),
          ],
        ),
      ],
    );
  }
}
