// 移动端「本机诊断日志」全屏页：仅展示当前手机本机运行、网络异常与崩溃日志（服务端日志仅限 Web 端查看）。
import 'package:material_ui/material_ui.dart';

import '../../ui/core/optical_surface.dart';
import '../../ui/theme/optical_theme.dart';
import 'widgets/local_logs_tab.dart';

/// 本机诊断日志全屏页。
class SystemLogsScreen extends StatelessWidget {
  const SystemLogsScreen({super.key});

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
                  title: '本机诊断日志',
                  subtitle: '仅展示当前手机本机日志 · 服务端日志请在 Web 端查看',
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                Divider(height: 1, color: theme.divider),
                const Expanded(
                  child: LocalLogsTab(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
