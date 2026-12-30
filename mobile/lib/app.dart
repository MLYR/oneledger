// OneLedger 应用根组件：装配 GoRouter 鉴权守卫、后台隐私遮罩、自动锁屏与光学玻璃作用域。
import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prism_ui/prism_ui.dart' as prism;

import 'app_support_widgets.dart';
import 'core/config/app_config.dart';
import 'core/logging/app_logger.dart';
import 'core/providers/core_providers.dart';
import 'features/accounts/account_detail_screen.dart';
import 'features/auth/auth_controller.dart';
import 'features/auth/auth_models.dart';
import 'features/auth/biometric_lock_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/auto_bookkeeping/auto_bookkeeping_screen.dart';
import 'features/investments/position_detail_screen.dart';
import 'features/settings/exchange_connections_screen.dart';
import 'features/settings/ops_tools_screen.dart';
import 'features/settings/preferences_screen.dart';
import 'features/settings/system_logs_screen.dart';
import 'features/settings/totp_manage_screen.dart';
import 'features/update/app_update_screen.dart';
import 'features/shell/app_shell.dart';
import 'features/shell/settings_screen.dart';
import 'features/shell/shell_tabs.dart';
import 'features/theme_studio/theme_studio_screen.dart';
import 'ui/core/optical_scroll_behavior.dart';
import 'ui/glass/optical_glass_host.dart';
import 'ui/motion/motion_tokens.dart';
import 'ui/theme/optical_theme.dart';
import 'ui/theme/theme_controller.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// 是否在生物识别锁屏挂载时自动弹出系统认证弹窗（组件测试可 override 为 false）。
final biometricAutoPromptProvider = Provider<bool>((ref) => true);

/// 记录移动端二级页面路由切换面包屑（轻量落盘并自动同步至服务端 `mobile.jsonl`）。
class _AppRouteLogObserver extends NavigatorObserver {
  void _record(String action, Route<dynamic>? route) {
    final name = route?.settings.name;
    if (name == null || name.isEmpty || name == '/splash') return;
    AppLogger.instance.info(
      '移动端页面$action：$name',
      category: 'client',
      loggerName: 'mobile.route',
      context: <String, dynamic>{'action': action, 'route': name},
      autoEnqueueUpload: true,
    );
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _record('进入', route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _record('切换', newRoute);
  }
}

/// 全局路由 Provider：依据认证状态重定向至启动页、登录页、生物识别锁屏或主壳。
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = ref.watch(authRouterRefreshProvider);
  final autoPrompt = ref.watch(biometricAutoPromptProvider);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/overview',
    observers: <NavigatorObserver>[_AppRouteLogObserver()],
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final authStatus = ref.read(authControllerProvider).status;
      final loc = state.matchedLocation;

      if (authStatus == AuthStatus.loading) {
        return loc == '/splash' ? null : '/splash';
      }
      if (authStatus == AuthStatus.unauthenticated ||
          authStatus == AuthStatus.needsSetup ||
          authStatus == AuthStatus.totpPending) {
        return loc == '/login' ? null : '/login';
      }
      if (authStatus == AuthStatus.locked) {
        return loc == '/lock' ? null : '/lock';
      }
      if (loc == '/splash' || loc == '/login' || loc == '/lock') {
        return '/overview';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const AuthSplashScreen(),
      ),
      GoRoute(
        path: '/login',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: '/lock',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => BiometricLockScreen(autoPromptOnMount: autoPrompt),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/overview', builder: (_, _) => const OverviewTab()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/ledger-invest',
                builder: (_, _) => const LedgerInvestTab(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/accounts', builder: (_, _) => const AccountsTab()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/settings', builder: (_, _) => const SettingsTab()),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/investments/position/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => PositionDetailScreen(
          positionId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/accounts/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, state) => AccountDetailScreen(
          accountId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/settings/theme-studio',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const ThemeStudioScreen(),
      ),
      GoRoute(
        path: '/settings/auto-bookkeeping',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, _) => AutoBookkeepingScreen(
          onBack: () => context.pop(),
        ),
      ),
      GoRoute(
        path: '/settings/exchanges',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const ExchangeConnectionsScreen(),
      ),
      GoRoute(
        path: '/settings/preferences',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const PreferencesScreen(),
      ),
      GoRoute(
        path: '/settings/totp',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const TotpManageScreen(),
      ),
      GoRoute(
        path: '/settings/ops',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const OpsToolsScreen(),
      ),
      GoRoute(
        path: '/settings/logs',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const SystemLogsScreen(),
      ),
      GoRoute(
        path: '/settings/update',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (_, _) => const AppUpdateScreen(),
      ),
    ],
  );
});

/// 应用根 Widget：监听前后台生命周期并同步光学玻璃档位到全局控制器。
class OneLedgerApp extends ConsumerStatefulWidget {
  const OneLedgerApp({super.key});

  @override
  ConsumerState<OneLedgerApp> createState() => _OneLedgerAppState();
}

class _OneLedgerAppState extends ConsumerState<OneLedgerApp>
    with WidgetsBindingObserver {
  DateTime? _pausedAt;
  bool _obscuredInSwitcher = false;
  final _themeCache = ResolvedAppThemesCache();
  late final OpticalGlassHostController _glassController =
      OpticalGlassHostController(
        requestedTier: ref.read(themeControllerProvider).glassTier,
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _glassController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final auth = ref.read(authControllerProvider);
    final privacy = ref.read(themeControllerProvider).privacyMode;
    final shouldObscure =
        auth.status == AuthStatus.authenticated &&
        (privacy || auth.biometricLockEnabled);

    // 切到后台或系统多任务预览时立即盖上隐私遮罩，防止资产金额泄露。
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (state == AppLifecycleState.paused) {
        _pausedAt = DateTime.now();
        if (auth.status == AuthStatus.authenticated) {
          unawaited(ref.read(clientLogReporterProvider).flushPendingUploads());
        }
      }
      if (shouldObscure && !_obscuredInSwitcher) {
        setState(() => _obscuredInSwitcher = true);
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_obscuredInSwitcher) {
        setState(() => _obscuredInSwitcher = false);
      }
      final pausedAt = _pausedAt;
      _pausedAt = null;
      // 后台驻留超过 60s 触发生物识别锁屏；否则在已认证状态下静默补发离线 Outbox。
      if (pausedAt != null &&
          DateTime.now().difference(pausedAt) >= const Duration(seconds: 60)) {
        ref.read(authControllerProvider.notifier).lockIfEnabled();
      } else if (auth.status == AuthStatus.authenticated) {
        unawaited(ref.read(outboxSyncServiceProvider).flushPending());
        unawaited(ref.read(clientLogReporterProvider).flushPendingUploads());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(themeControllerProvider);
    final router = ref.watch(appRouterProvider);
    final platformBrightness = MediaQuery.platformBrightnessOf(context);
    final highContrast = MediaQuery.maybeHighContrastOf(context) ?? false;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    // 将应用内「减少动效」与「弹性动效」彻底解耦：关弹性只去弹簧过冲，不再误降级底栏与淡切。
    final appReduceMotion = settings.reduceMotion;
    final motionOff = appReduceMotion || disableAnimations;
    final elasticMotion = settings.elasticMotionEnabled && !motionOff;
    // 复用缓存后的主题对象，避免非主题重建触发 prism.Theme 全树扩散与 OpticalThemeCrossFade 误截屏。
    final themes = _themeCache.resolve(
      settings: settings,
      platformBrightness: platformBrightness,
      reduceMotion: appReduceMotion,
    );
    final opticalTheme = themes.opticalTheme;

    if (_glassController.requestedTier != settings.glassTier) {
      _glassController.setRequestedTier(settings.glassTier);
    }

    final plateTransmission =
        settings.glassTier != OpticalGlassTier.solid && !highContrast;
    final frosted = settings.glassTier == OpticalGlassTier.light;
    final artworkVisible =
        settings.backdropMode == OpticalBackdropMode.wallpaper &&
        settings.wallpaperPath != null &&
        settings.wallpaperPath!.isNotEmpty;

    // Debug 模式下关闭自动帧率降级采样，避免调试卡顿误锁死低档玻璃。
    return OpticalTheme(
      data: opticalTheme,
      reduceMotion: appReduceMotion,
      elasticMotion: elasticMotion,
      preferPlainSurfaces: highContrast,
      plateTransmission: plateTransmission,
      frosted: frosted,
      artworkVisible: artworkVisible,
      backdropMode: settings.backdropMode,
      wallpaperBlurSigma: settings.wallpaperBlurSigma,
      child: PrismGlassStage(
        controller: _glassController,
        autoAttachFrameMetrics: !kDebugMode,
        reduceTransparency: false,
        highContrast: highContrast,
        lowRamDevice: false,
        refractionEnabled: settings.gpuRefractionEnabled,
        appBuilder: (quality, home) => MaterialApp.router(
          title: AppConfig.appName,
          debugShowCheckedModeBanner: false,
          scrollBehavior: const OneLedgerScrollBehavior(),
          themeMode: settings.themeMode,
          theme: themes.lightTheme,
          darkTheme: themes.darkTheme,
          themeAnimationDuration: disableAnimations
              ? Duration.zero
              : (appReduceMotion
                  ? OpticalMotion.reducedFade
                  : const Duration(milliseconds: 240)),
          localizationsDelegates: const [
            PrismStringsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          routerConfig: router,
          builder: (context, child) {
            final factor = MediaQuery.textScalerOf(context).scale(1.0);
            final size = MediaQuery.sizeOf(context);
            final prismTheme = themes.prismTheme;
            final liquidEnabled = quality != null;
            return prism.Theme(
              data: prismTheme,
              child: prism.MeasureScope(
                measure: prism.Measure.of(context, factor),
                child: prism.LiquidGlassScope(
                  enabled: liquidEnabled,
                  quality: quality ?? prism.LiquidGlassQuality.standard,
                  child: prism.LiquidGlassHost(
                    enabled: liquidEnabled,
                    child: OpticalThemeCrossFade(
                      theme: prismTheme,
                      animationsDisabled: motionOff,
                      child: prism.ViewScope(
                        size: size,
                        isMobile: size.width < 780,
                        child: prism.ButtonTheme(
                          data: themes.prismButtons,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              child ?? const SizedBox.shrink(),
                              if (_obscuredInSwitcher)
                                const PrivacySwitcherCurtain(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        child: const SizedBox.shrink(),
      ),
    );
  }
}
