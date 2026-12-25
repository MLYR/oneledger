import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oneledger_mobile/app.dart';
import 'package:oneledger_mobile/core/database/outbox_sync_service.dart';
import 'package:oneledger_mobile/core/network/api_client.dart';
import 'package:oneledger_mobile/core/providers/core_providers.dart';
import 'package:oneledger_mobile/core/security/biometric_service.dart';
import 'package:oneledger_mobile/core/security/token_storage.dart';
import 'package:oneledger_mobile/ui/theme/optical_theme.dart';
import 'package:oneledger_mobile/ui/theme/theme_controller.dart';

class _MockAuthAdapter implements HttpClientAdapter {
  _MockAuthAdapter({this.requireTotp = false});

  final bool requireTotp;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    ResponseBody jsonResp(int code, Map<String, dynamic> body) {
      return ResponseBody.fromString(
        jsonEncode(body),
        code,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }

    if (options.path == '/auth/status') {
      return jsonResp(200, {'initialized': true});
    }
    if (options.path == '/auth/login') {
      if (requireTotp) {
        return jsonResp(200, {
          'totp_required': true,
          'pending_token': 'pending_123',
        });
      }
      return jsonResp(200, {
        'access_token': 'acc_login',
        'refresh_token': 'ol_rt_login',
        'expires_in': 900,
        'totp_required': false,
        'user': {
          'id': 'u-1',
          'email': 'owner@oneledger.app',
          'base_currency': 'CNY',
          'timezone': 'Asia/Shanghai',
          'totp_enabled': false,
        },
      });
    }
    if (options.path == '/auth/totp/verify') {
      return jsonResp(200, {
        'access_token': 'acc_totp',
        'refresh_token': 'ol_rt_totp',
        'expires_in': 900,
        'totp_required': false,
        'user': {
          'id': 'u-1',
          'email': 'owner@oneledger.app',
          'base_currency': 'CNY',
          'timezone': 'Asia/Shanghai',
          'totp_enabled': true,
        },
      });
    }
    return jsonResp(200, {'message': 'ok'});
  }

  @override
  void close({bool force = false}) {}
}

class _NoopOutboxSyncService implements OutboxSyncService {
  @override
  Future<OutboxFlushResult> flushPending() async =>
      const OutboxFlushResult(succeeded: 0, failed: 0);
}

void main() {
  test('Theme catalog has 16 OneLedger presets, migrates legacy IDs, and keeps financial colors decoupled', () {
    expect(
      OneLedgerThemeCatalog.presets.length,
      OneLedgerThemeCatalog.expectedPresetCount,
    );
    final lightGroups = OneLedgerThemeCatalog.groups(isDark: false);
    final darkGroups = OneLedgerThemeCatalog.groups(isDark: true);
    expect(lightGroups.length, 8);
    expect(darkGroups.length, 8);
    expect(lightGroups.first.isFlagship, isTrue);
    expect(lightGroups.first.familyId, OneLedgerThemeCatalog.flagshipFamilyId);
    expect(
      OneLedgerThemeCatalog.migrateFamilyId('mascot'),
      OneLedgerThemeCatalog.flagshipFamilyId,
    );
    expect(
      OneLedgerThemeCatalog.resolveForMode('mascot-light', isDark: false).id,
      'oneledger-flagship-light',
    );

    const settings = ThemeSettings(
      familyId: 'nordic-slate',
      customAccentArgb: 0xFF7C3AED,
      pnlScheme: PnlColorScheme.cn,
    );
    final resolved = settings.resolve(Brightness.light);
    expect(resolved.primary.toARGB32(), 0xFF7C3AED);
    expect(resolved.finance.pnlUp.toARGB32(), 0xFFDC2626);
    expect(resolved.finance.pnlDown.toARGB32(), 0xFF15803D);

    // 默认壁纸遮罩与卡片表面不透明度均为 25%，且支持 0%–100% 无损生效
    expect(settings.surfaceOpacityPercent, 25);
    expect(settings.scrimAlpha, ThemeStudioConstants.defaultScrimAlpha);
    expect(((settings.scrimAlpha / 255.0) * 100).round(), 25);
    expect(resolved.effectiveCardSurface().a, closeTo(0.25, 0.02));
    expect(resolved.supportsTranslucentGlass(glassAlpha: 0.58), isTrue);

    final zeroTheme = settings
        .copyWith(surfaceOpacityPercent: 0, scrimAlpha: 0)
        .resolve(Brightness.light);
    expect(zeroTheme.effectiveCardSurface().a, 0.0);
    expect(zeroTheme.backdropScrimAlpha, 0);

    final fullTheme = settings
        .copyWith(surfaceOpacityPercent: 100, scrimAlpha: 255)
        .resolve(Brightness.light);
    expect(fullTheme.effectiveCardSurface().a, 1.0);
    expect(fullTheme.backdropScrimAlpha, 255);

    // 任意低不透明度 + 壁纸模式下，文字极性始终与当前明暗主题一致（绝不翻白/翻黑）
    for (final opacity in [0, 10, 25]) {
      for (final scrim in [0, 64]) {
        final lightArt = settings
            .copyWith(
              backdropMode: OpticalBackdropMode.wallpaper,
              wallpaperPath: '/tmp/fake.png',
              surfaceOpacityPercent: opacity,
              scrimAlpha: scrim,
            )
            .resolve(Brightness.light);
        expect(
          lightArt
              .cardInk(
                lightArt.text,
                plain: false,
                art: true,
                hero: true,
                plates: true,
                frosted: false,
              )
              .computeLuminance(),
          lessThan(0.25),
        );
        expect(
          lightArt
              .cardInk(
                lightArt.textDim,
                plain: false,
                art: true,
                hero: true,
                plates: true,
                frosted: false,
              )
              .computeLuminance(),
          lessThan(0.25),
        );

        final darkArt = settings
            .copyWith(
              themeMode: ThemeMode.dark,
              backdropMode: OpticalBackdropMode.wallpaper,
              wallpaperPath: '/tmp/fake.png',
              surfaceOpacityPercent: opacity,
              scrimAlpha: scrim,
            )
            .resolve(Brightness.dark);
        expect(
          darkArt
              .cardInk(
                darkArt.text,
                plain: false,
                art: true,
                hero: true,
                plates: true,
                frosted: false,
              )
              .computeLuminance(),
          greaterThan(0.30),
        );
        expect(
          darkArt
              .cardInk(
                darkArt.textDim,
                plain: false,
                art: true,
                hero: true,
                plates: true,
                frosted: false,
              )
              .computeLuminance(),
          greaterThan(0.30),
        );
      }
    }
  });

  testWidgets('OneLedgerApp renders 5-slot NavigationDock, opens QuickEntrySheet, and opens 3-Tab Appearance page', (tester) async {
    final storage = InMemoryTokenStorage(
      accessToken: 'acc_1',
      refreshToken: 'ol_rt_1',
      userJson: const {
        'id': 'u-1',
        'email': 'owner@oneledger.app',
        'base_currency': 'CNY',
        'timezone': 'Asia/Shanghai',
        'totp_enabled': false,
      },
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          biometricServiceProvider.overrideWithValue(
            FakeBiometricService(available: false),
          ),
          pendingOutboxCountProvider.overrideWith((ref) => Stream.value(0)),
          outboxSyncServiceProvider.overrideWithValue(_NoopOutboxSyncService()),
          apiDioProvider.overrideWithValue(
            createApiDio(
              tokenStorage: storage,
              baseUrl: 'https://test.local/api/v1',
              httpClientAdapter: _MockAuthAdapter(),
            ),
          ),
        ],
        child: const OneLedgerApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('总览'), findsWidgets);
    expect(find.text('账本'), findsWidgets);
    expect(find.byKey(const ValueKey('dock_quick_entry_btn')), findsOneWidget);
    expect(find.text('账户'), findsWidgets);
    expect(find.text('设置'), findsWidgets);

    // 点击中央独立主色圆章「+」弹出手动记一笔抽屉
    await tester.tap(find.byKey(const ValueKey('dock_quick_entry_btn')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('手动记一笔'), findsOneWidget);
    expect(find.text('自动记账'), findsOneWidget);
    // 关闭抽屉后仍在原「总览」页
    await tester.tapAt(const Offset(20, 40));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('手动记一笔'), findsNothing);
    expect(find.text('总净资产'), findsOneWidget);

    await tester.tap(find.text('账本').last, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('记账'), findsOneWidget);
    expect(find.text('投资'), findsOneWidget);

    await tester.tap(find.text('投资'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('持仓'), findsOneWidget);
    expect(find.text('合约'), findsOneWidget);

    await tester.tap(find.text('合约'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('币安合约仓位与历史流水（P2-M4）'), findsOneWidget);

    await tester.tap(find.text('设置').last, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('外观与材质'), findsOneWidget);
    expect(find.text('涨跌色语义'), findsNothing);
    expect(find.text('指纹 / 面容解锁'), findsOneWidget);

    await tester.tap(find.text('外观与材质'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('外观与材质'), findsOneWidget);
    expect(find.byKey(const ValueKey('studio_live_preview')), findsOneWidget);
    expect(find.byKey(const ValueKey('studio_tab_palette')), findsOneWidget);
    expect(find.byKey(const ValueKey('studio_tab_backdrop')), findsOneWidget);
    expect(find.byKey(const ValueKey('studio_tab_material')), findsOneWidget);
    expect(find.byKey(const ValueKey('accent_hex_input')), findsNothing);
    expect(find.byKey(const ValueKey('accent_hex_apply_btn')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('studio_tab_material')));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('全局材质档位'), findsOneWidget);
    expect(find.byKey(const ValueKey('studio_live_preview')), findsOneWidget);
  });

  testWidgets('Unauthenticated user logs in with 2FA TOTP without server URL field', (tester) async {
    final storage = InMemoryTokenStorage();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          biometricServiceProvider.overrideWithValue(
            FakeBiometricService(available: false),
          ),
          pendingOutboxCountProvider.overrideWith((ref) => Stream.value(0)),
          outboxSyncServiceProvider.overrideWithValue(_NoopOutboxSyncService()),
          apiDioProvider.overrideWithValue(
            createApiDio(
              tokenStorage: storage,
              baseUrl: 'https://test.local/api/v1',
              httpClientAdapter: _MockAuthAdapter(requireTotp: true),
            ),
          ),
        ],
        child: const OneLedgerApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const Key('login_email_field')), findsOneWidget);
    expect(find.byKey(const Key('login_password_field')), findsOneWidget);
    expect(find.textContaining('服务器地址'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('login_email_field')),
      'owner@oneledger.app',
    );
    await tester.enterText(
      find.byKey(const Key('login_password_field')),
      'secret123',
    );
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byKey(const Key('totp_code_field')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('totp_code_field')), '123456');
    await tester.tap(find.byKey(const Key('totp_submit_button')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('总览'), findsWidgets);
    expect(await storage.readRefreshToken(), 'ol_rt_totp');
  });

  testWidgets('Saved session with biometrics enabled shows BiometricLockScreen and unlocks', (tester) async {
    final storage = InMemoryTokenStorage(
      accessToken: 'acc_saved',
      refreshToken: 'ol_rt_saved',
      userJson: const {
        'id': 'u-1',
        'email': 'owner@oneledger.app',
        'base_currency': 'CNY',
        'timezone': 'Asia/Shanghai',
        'totp_enabled': false,
      },
    );
    final bio = FakeBiometricService(available: true, shouldSucceed: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          biometricServiceProvider.overrideWithValue(bio),
          biometricAutoPromptProvider.overrideWithValue(false),
          pendingOutboxCountProvider.overrideWith((ref) => Stream.value(0)),
          outboxSyncServiceProvider.overrideWithValue(_NoopOutboxSyncService()),
          apiDioProvider.overrideWithValue(
            createApiDio(
              tokenStorage: storage,
              baseUrl: 'https://test.local/api/v1',
              httpClientAdapter: _MockAuthAdapter(),
            ),
          ),
        ],
        child: const OneLedgerApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('OneLedger 已锁定'), findsOneWidget);
    await tester.tap(find.byKey(const Key('biometric_unlock_button')));
    await tester.pump(const Duration(milliseconds: 400));

    expect(bio.authenticateCalls, 1);
    expect(find.text('总览'), findsWidgets);
  });
}
