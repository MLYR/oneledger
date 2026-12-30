// 应用根级辅助组件：启动过渡页、多任务隐私遮罩与 `prism_ui` 中文本地化文案。
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'core/config/app_config.dart';
import 'ui/brand/oneledger_brand_mark.dart';
import 'ui/theme/optical_theme.dart';
import 'ui/theme/theme_settings.dart';

/// 缓存后的应用级主题对象包，避免根组件因玻璃档位/遮罩切换重建时反复构造主题实例。
class ResolvedAppThemeBundle {
  const ResolvedAppThemeBundle({
    required this.opticalTheme,
    required this.lightTheme,
    required this.darkTheme,
    required this.prismTheme,
    required this.prismButtons,
  });

  final OpticalThemeData opticalTheme;
  final ThemeData lightTheme;
  final ThemeData darkTheme;
  final prism.ThemeData prismTheme;
  final prism.ButtonThemeData prismButtons;
}

/// 按 `(settings 引用, platformBrightness, reduceMotion)` 缓存解析结果，阻断无谓 `_InheritedTheme` 广播。
class ResolvedAppThemesCache {
  ThemeSettings? _settings;
  Brightness? _brightness;
  bool? _reduceMotion;
  ResolvedAppThemeBundle? _bundle;

  ResolvedAppThemeBundle resolve({
    required ThemeSettings settings,
    required Brightness platformBrightness,
    required bool reduceMotion,
  }) {
    final cached = _bundle;
    if (cached != null &&
        identical(settings, _settings) &&
        platformBrightness == _brightness &&
        reduceMotion == _reduceMotion) {
      return cached;
    }
    final opticalTheme = settings.resolve(platformBrightness);
    final bundle = ResolvedAppThemeBundle(
      opticalTheme: opticalTheme,
      lightTheme: settings
          .resolve(Brightness.light)
          .toMaterialTheme(reduceMotion: reduceMotion),
      darkTheme: settings
          .resolve(Brightness.dark)
          .toMaterialTheme(reduceMotion: reduceMotion),
      prismTheme: opticalTheme.prismTheme,
      prismButtons: opticalTheme.prismButtons,
    );
    _settings = settings;
    _brightness = platformBrightness;
    _reduceMotion = reduceMotion;
    _bundle = bundle;
    return bundle;
  }
}

/// 启动鉴权状态读取期间显示的过渡页。
class AuthSplashScreen extends StatelessWidget {
  const AuthSplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const OneLedgerBackdrop(),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const OneLedgerBrandMark(size: 56),
                const SizedBox(height: 14),
                Text(
                  AppConfig.appName,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: theme.text,
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: theme.primary,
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

/// 应用切入后台/多任务切换器时覆盖全屏的隐私保护遮罩。
class PrivacySwitcherCurtain extends StatelessWidget {
  const PrivacySwitcherCurtain({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
    return ColoredBox(
      color: theme.background,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const OneLedgerBrandMark(size: 56),
            const SizedBox(height: 12),
            Text(
              '洞见账 隐私保护中',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: theme.textDim,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 为 `prism_ui` 通用控件提供简体中文本地化文案的 Delegate。
class PrismStringsDelegate
    extends LocalizationsDelegate<prism.UiLocalizations> {
  const PrismStringsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<prism.UiLocalizations> load(Locale locale) =>
      SynchronousFuture<prism.UiLocalizations>(_PrismStrings());

  @override
  bool shouldReload(covariant PrismStringsDelegate old) => false;
}

class _PrismStrings implements prism.UiLocalizations {
  @override
  String get back => '返回';
  @override
  String get cancel => '取消';
  @override
  String get clearSearch => '清除搜索';
  @override
  String get close => '关闭';
  @override
  String get copy => '复制';
  @override
  String get cut => '剪切';
  @override
  String get dialog => '对话框';
  @override
  String get hidePassword => '隐藏密码';
  @override
  String get more => '更多';
  @override
  String get noSearchResults => '未找到结果';
  @override
  String get paste => '粘贴';
  @override
  String get reset => '重置';
  @override
  String get select => '选择';
  @override
  String get search => '搜索';
  @override
  String get selectAll => '全选';
  @override
  String get showLess => '收起';
  @override
  String get showMore => '展开';
  @override
  String get showPassword => '显示密码';
  @override
  String get sort => '排序';
  @override
  String get submit => '提交';
}
