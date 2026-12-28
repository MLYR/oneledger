// 移动端「系统诊断与日志」全屏页：双 Tab（服务端日志 + 本机诊断日志）。
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import '../shared/optical_state_widgets.dart';
import 'widgets/local_logs_tab.dart';
import 'widgets/server_logs_tab.dart';

/// 系统诊断与日志全屏页。
class SystemLogsScreen extends StatefulWidget {
  const SystemLogsScreen({super.key});

  @override
  State<SystemLogsScreen> createState() => _SystemLogsScreenState();
}

class _SystemLogsScreenState extends State<SystemLogsScreen> {
  int _tabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final theme = OpticalTheme.of(context);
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
                  title: '系统诊断与日志',
                  subtitle: '服务端全链路异常台账 · 本机崩溃与网络诊断',
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: OpticalFilterPill(
                          label: '服务端日志',
                          leadingIcon: LucideIcons.server,
                          selected: _tabIndex == 0,
                          onTap: () => setState(() => _tabIndex = 0),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OpticalFilterPill(
                          label: '本机诊断日志',
                          leadingIcon: LucideIcons.smartphone,
                          selected: _tabIndex == 1,
                          onTap: () => setState(() => _tabIndex = 1),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: theme.divider),
                Expanded(
                  child: IndexedStack(
                    index: _tabIndex,
                    children: const [
                      ServerLogsTab(),
                      LocalLogsTab(),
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
