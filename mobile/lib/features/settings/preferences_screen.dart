import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_exception.dart';
import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../shared/optical_state_widgets.dart';
import 'settings_models.dart';
import 'settings_providers.dart';

/// 系统偏好全屏设置页（主币种、主时区、行情刷新模式）。
class PreferencesScreen extends ConsumerStatefulWidget {
  const PreferencesScreen({super.key});

  @override
  ConsumerState<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends ConsumerState<PreferencesScreen> {
  String _currency = 'CNY';
  String _timezone = 'Asia/Shanghai';
  String _refreshMode = 'auto';
  UiPrefsData _baseUiPrefs = const UiPrefsData();
  bool _initialized = false;
  bool _saving = false;
  String? _error;

  void _hydrate(UserSettingsData data) {
    if (_initialized) return;
    _currency = data.baseCurrency.toUpperCase();
    _timezone = data.timezone;
    _refreshMode = data.uiPreferences.marketRefreshMode;
    _baseUiPrefs = data.uiPreferences;
    _initialized = true;
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(settingsRepositoryProvider).updateSettings(
            baseCurrency: _currency,
            timezone: _timezone,
            uiPreferences: _baseUiPrefs.copyWith(
              marketRefreshMode: _refreshMode,
            ),
          );
      ref.invalidate(userSettingsProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('偏好设置已保存')),
      );
      context.pop();
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (_) {
      setState(() => _error = '保存偏好设置失败，请稍后重试');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final asyncSettings = ref.watch(userSettingsProvider);
    if (asyncSettings.hasValue) {
      _hydrate(asyncSettings.requireValue);
    }
    final currencyOptions = <String>{
      ...kSupportedBaseCurrencies,
      _currency,
    }.toList(growable: false);
    final timezoneItems = <({String id, String label})>[
      if (!kCommonTimezones.any((t) => t.id == _timezone))
        (id: _timezone, label: _timezone),
      ...kCommonTimezones,
    ];
    final bottomPad = MediaQuery.viewPaddingOf(context).bottom + 28;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const OneLedgerBackdrop(),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                OpticalPageBar(
                  title: '偏好设置',
                  subtitle: '主币种 · 主时区 · 行情刷新策略',
                  onBack: () => context.pop(),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(16, 6, 16, bottomPad),
                    children: [
                      if (!_initialized && asyncSettings.isLoading)
                        const OpticalSkeletonView(
                          preset: OpticalSkeletonPreset.listPage,
                          caption: '正在读取系统偏好...',
                        )
                      else if (!_initialized && asyncSettings.hasError)
                        OpticalErrorStateCard(
                          message: formatFriendlyError(
                            asyncSettings.error!,
                            fallback: '无法读取偏好设置，请稍后重试',
                          ),
                          onRetry: () => ref.invalidate(userSettingsProvider),
                        )
                      else
                        OpticalSurfaceCard(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                '主币种',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: OpticalSurfaceCard.inkOnCard(
                                    context,
                                    theme.textDim,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: currencyOptions.map((code) {
                                  return OpticalFilterPill(
                                    label: code,
                                    selected: _currency == code,
                                    onTap: _saving
                                        ? () {}
                                        : () => setState(() => _currency = code),
                                  );
                                }).toList(growable: false),
                              ),
                              const SizedBox(height: 18),
                              Text(
                                '主时区',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: OpticalSurfaceCard.inkOnCard(
                                    context,
                                    theme.textDim,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                initialValue: _timezone,
                                isExpanded: true,
                                items: timezoneItems
                                    .map(
                                      (tz) => DropdownMenuItem<String>(
                                        value: tz.id,
                                        child: Text(
                                          tz.label,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(growable: false),
                                onChanged: _saving
                                    ? null
                                    : (val) {
                                        if (val != null) {
                                          setState(() => _timezone = val);
                                        }
                                      },
                              ),
                              const SizedBox(height: 18),
                              Text(
                                '行情刷新策略',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: OpticalSurfaceCard.inkOnCard(
                                    context,
                                    theme.textDim,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              _RefreshModeTile(
                                icon: LucideIcons.wifi,
                                title: '自动刷新（仅开盘时段）',
                                subtitle: '秒开读缓存，交易时段后台更新，休市与周末零外网请求。',
                                selected: _refreshMode == 'auto',
                                onTap: _saving
                                    ? null
                                    : () => setState(() => _refreshMode = 'auto'),
                              ),
                              const SizedBox(height: 8),
                              _RefreshModeTile(
                                icon: LucideIcons.wifiOff,
                                title: '仅手动刷新（离线模式）',
                                subtitle: '暂停全部自动联网与定时轮询，仅手动刷新时请求行情。',
                                selected: _refreshMode == 'manual_only',
                                onTap: _saving
                                    ? null
                                    : () => setState(
                                          () => _refreshMode = 'manual_only',
                                        ),
                              ),
                              if (_error != null) ...[
                                const SizedBox(height: 12),
                                Text(
                                  _error!,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: theme.finance.danger,
                                  ),
                                ),
                              ],
                              const SizedBox(height: 20),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                onPressed: _saving ? null : _save,
                                child: _saving
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('保存设置'),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RefreshModeTile extends StatelessWidget {
  const _RefreshModeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    final dimInk = OpticalSurfaceCard.inkOnCard(context, theme.textDim);
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(theme.cornerRadius - 4),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? theme.activeFill : theme.surfaceRaised,
            borderRadius: BorderRadius.circular(theme.cornerRadius - 4),
            border: Border.all(
              color: selected
                  ? theme.signal.withValues(alpha: 0.65)
                  : theme.divider,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: selected ? theme.activeInk : dimInk),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: selected ? theme.activeInk : theme.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.4,
                        color: dimInk,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
