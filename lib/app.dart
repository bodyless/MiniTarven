import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'logic/resume_redraw.dart';
import 'platform/host.dart';
import 'screens/shell_screen.dart';
import 'services/repository.dart';
import 'state/tavern_controller.dart';
import 'state/tavern_scope.dart';
import 'theme/tavern_theme.dart';
import 'widgets/phone_column_frame.dart';

class MiniTarvenApp extends StatefulWidget {
  const MiniTarvenApp({super.key});

  @override
  State<MiniTarvenApp> createState() => _MiniTarvenAppState();
}

class _MiniTarvenAppState extends State<MiniTarvenApp> with WidgetsBindingObserver {
  TavernController? _controller;
  Object? _error;
  late final ResumeRedraw _resumeRedraw = ResumeRedraw(_redrawAfterResume);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _resumeRedraw.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 原生侧会把 TextureView 重新挂上。这里再补几帧，避免第一帧落在已经失效的表面上。
    if (!redrawAfterResume(currentHost())) return;
    _resumeRedraw.onLifecycle(state);
  }

  void _redrawAfterResume() {
    if (!mounted) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    setState(() {});
    // framesEnabled 还没打开时，普通 scheduleFrame 会被丢掉。
    WidgetsBinding.instance.scheduleForcedFrame();
  }

  Future<void> _open() async {
    try {
      final controller = TavernController(await Repository.open());
      await controller.load();
      if (!mounted) return;
      setState(() => _controller = controller);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final host = currentHost();
    return MaterialApp(
      title: '迷你酒馆',
      debugShowCheckedModeBanner: false,
      theme: tavernTheme(),
      scrollBehavior: scrollDragIncludesMouse(host) ? const _WindowsScrollBehavior() : null,
      builder: (context, child) {
        final page = limitsContentToPhoneColumn(host)
            ? PhoneColumnFrame(child: child ?? const SizedBox.shrink())
            : child ?? const SizedBox.shrink();
        if (controller == null) return page;
        return ListenableBuilder(
          listenable: controller,
          builder: (context, routed) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(controller.settings.textScale)),
              child: routed!,
            );
          },
          child: page,
        );
      },
      home: _buildHome(),
    );
  }

  Widget _buildHome() {
    if (_error != null) {
      return Scaffold(
        body: Center(child: Text('无法打开本地存档\n$_error', textAlign: TextAlign.center)),
      );
    }
    final controller = _controller;
    if (controller == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return TavernScope(controller: controller, child: const ShellScreen());
  }
}

/// 在框架默认的触摸、触控笔和触控板之外，允许用鼠标拖动列表。
class _WindowsScrollBehavior extends MaterialScrollBehavior {
  const _WindowsScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {...super.dragDevices, PointerDeviceKind.mouse};
}
