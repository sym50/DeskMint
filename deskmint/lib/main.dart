import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart';
import 'models/shortcut_item.dart';
import 'services/config_service.dart';
import 'services/shortcut_library.dart';
import 'services/tray_service.dart';
import 'services/window_bounds_service.dart';
import 'shell.dart';
import 'src/rust/icon_actions.dart';
import 'theme/ypm_theme.dart';
import 'widgets/liquid_glass.dart';
import 'widgets/titlebar.dart';

String? _parseFolderIconArg(List<String> args) {
  for (int i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '--folder-icon' && i + 1 < args.length) {
      return args[i + 1];
    }
    if (a.startsWith('--folder-icon=')) {
      return a.substring('--folder-icon='.length);
    }
  }
  return null;
}

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  unawaited(warmUpLiquidGlassShader());
  await windowManager.ensureInitialized();
  await windowManager.setPreventClose(true);

  final folderIconPath = _parseFolderIconArg(args);
  final startMinimized = args.contains('--minimized') && folderIconPath == null;

  final controller = AppController();
  DeskMintConfigService.loadInto(controller);
  await controller.restoreSavedFontFile();

  if (controller.autoElevateOnStartup &&
      !startMinimized &&
      folderIconPath == null &&
      !args.contains('--no-elevate') &&
      !args.contains('--elevation-handoff')) {
    try {
      await ShortcutLibrary.initialize();
      controller.isAdmin = await administratorStatus();
      if (!controller.isAdmin) {
        await startAsAdministrator(executable: Platform.resolvedExecutable);
        exit(0);
      }
    } catch (_) {
      // Keep the normal window available if elevation is cancelled.
    }
  }

  if (folderIconPath != null && folderIconPath.trim().isNotEmpty) {
    controller.addDroppedFolder(folderIconPath.trim());
  }

  const windowOptions = WindowOptions(
    size: Size(980, 660),
    minimumSize: Size(
        WindowBoundsService.minimumWidth, WindowBoundsService.minimumHeight),
    titleBarStyle: TitleBarStyle.hidden,
    windowButtonVisibility: false,
  );

  final boundsService = WindowBoundsService();
  await windowManager.waitUntilReadyToShow(windowOptions);
  await boundsService.restoreOrCenter();
  boundsService.attach();

  runApp(DeskMintApp(controller: controller, boundsService: boundsService));
}

class DeskMintApp extends StatefulWidget {
  final AppController controller;
  final WindowBoundsService boundsService;
  const DeskMintApp(
      {super.key, required this.controller, required this.boundsService});

  @override
  State<DeskMintApp> createState() => _DeskMintAppState();
}

class _DeskMintAppState extends State<DeskMintApp>
    with WindowListener, WidgetsBindingObserver {
  final DeskMintConfigService _configService = DeskMintConfigService();
  late final DeskMintTrayService _tray;
  Timer? _guardTimer;
  bool _closing = false;
  bool _trayHintShown = false;

  AppController get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.systemDark =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark;
    _readSystemTextScale();
    _controller.addListener(_onStateChanged);
    windowManager.addListener(this);
    _tray = DeskMintTrayService(_controller,
        saveWindowBounds: widget.boundsService.saveNow);
    _tray.init();
    _guardTimer = Timer.periodic(
        const Duration(minutes: 2), (_) => _controller.runUpgradeGuard());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_controller.refreshShortcuts());
        unawaited(_controller.readStartupStatus());
        unawaited(_restoreStartupPreferences());
      }
    });
  }

  Future<void> _restoreStartupPreferences() async {
    await _controller.restoreSavedFontFile();
    try {
      await ShortcutLibrary.initialize();
      final admin = await administratorStatus();
      if (mounted) setState(() => _controller.isAdmin = admin);
      if (admin) {
        unawaited(readOverlayStatus().then((_) {}, onError: (_) {}));
      }
    } catch (_) {
      // The library reports native initialization errors in the main window.
    }
  }

  void _readSystemTextScale() {
    _controller.systemTextScale = WidgetsBinding
        .instance.platformDispatcher.textScaleFactor
        .clamp(.9, 1.2);
  }

  @override
  void didChangeTextScaleFactor() {
    setState(_readSystemTextScale);
  }

  @override
  void didChangePlatformBrightness() {
    setState(() {
      _controller.systemDark =
          WidgetsBinding.instance.platformDispatcher.platformBrightness ==
              Brightness.dark;
    });
  }

  void _onStateChanged() {
    _configService.scheduleSave(_controller);
  }

  @override
  void onWindowClose() async {
    if (_closing) return;
    if (_controller.iconOperationBusy) {
      _controller.showToast('请等待当前操作完成');
      return;
    }
    _closing = true;
    try {
      await widget.boundsService.saveNow();
      DeskMintConfigService.saveNow(_controller);
      if (_controller.autoRestoreOnUpgrade) {
        if (!_trayHintShown) {
          await _tray.showBackgroundNotice();
          _trayHintShown = true;
        }
        await windowManager.hide();
      } else {
        await _tray.exit();
      }
    } finally {
      _closing = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _guardTimer?.cancel();
    windowManager.removeListener(this);
    widget.boundsService.detach();
    _controller.removeListener(_onStateChanged);
    DeskMintConfigService.saveNow(_controller);
    _configService.dispose();
    _tray.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final theme = _controller.theme;
        return YpmThemeScope(
          theme: theme,
          child: WidgetsApp(
            title: 'DeskMint',
            color: theme.accentColor,
            debugShowCheckedModeBanner: false,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(_controller.effectiveTextScale),
              ),
              child: DefaultTextStyle(
                style: theme.body(),
                textHeightBehavior: YpmTheme.textHeightBehavior,
                child: ColoredBox(
                  color: theme.ground,
                  child: Column(
                    children: [
                      YpmTitleBar(onClose: () {
                        if (_controller.iconOperationBusy) {
                          _controller.showToast('请等待当前操作完成');
                        } else {
                          windowManager.close();
                        }
                      }),
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            child!,
                            if (_controller.toastMessage != null)
                              Positioned(
                                top: 12,
                                right: 20,
                                child: IgnorePointer(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 15,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: theme.ink,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      _controller.toastMessage!,
                                      style: theme.buttonLabel(
                                        emphasized: true,
                                        color: theme.ground,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            pageRouteBuilder:
                <T>(RouteSettings settings, WidgetBuilder builder) =>
                    PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, __) => builder(context),
            ),
            home: DeskMintShell(controller: _controller),
          ),
        );
      },
    );
  }
}
