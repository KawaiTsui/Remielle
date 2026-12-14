import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:screen_retriever/screen_retriever.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

part 'control_panel.dart';

const double _panelCursorWidth = 1;

class TodoSubtaskDragData {
  const TodoSubtaskDragData({required this.parentId, required this.subtaskId});
  final int parentId;
  final String subtaskId;
}

const _petStageWidth = 341.0;
const _petStageHeight = 298.0;
const _petBubbleGap = 20.0;
const _petBubbleWidth = 300.0;
const _petBubbleMinHeight = 270.0;
const _petBubbleTailHeight = 10.0;
const _bubbleDatePickerMinHeight = 460.0;
const _bubbleDatePickerDateOnlyMinHeight = 412.0;
const _bubbleDatePickerWindowPadding = 20.0;
const _bubbleWindowTitle = 'remielle-bubble';
const _minPetScale = 0.5;
const _maxPetScale = 2.0;
const _petScalePerDragPixel = 0.005;
const _remielleVersion = '1.1.1';
const _appFontFamily = 'Microsoft YaHei';
const _githubRepository = 'KawaiTsui/Remielle';
const _bubbleCursorWidth = 1.0;
const _bubbleSelectionColor = Color(0xffffb6c1);

const _menuTextStyle = TextStyle(fontSize: 12, color: Color(0xff4a4a4a));
const _menuShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(6)),
  side: BorderSide(color: Color(0xfffde8ed)),
);

enum _UpdateStatus { idle, available, downloading, failed }

class _UpdateInfo {
  const _UpdateInfo({
    required this.version,
    required this.downloadUrl,
    required this.sizeBytes,
  });
  final String version;
  final String downloadUrl;
  final int sizeBytes;
}

class _UpdateService {
  static File get requestFile =>
      File('${Directory.systemTemp.path}\\remielle-update-request.json');

  static Future<_UpdateInfo?> check() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(
        Uri.parse(
          'https://api.github.com/repos/$_githubRepository/releases?per_page=20',
        ),
      );
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'Remielle/$_remielleVersion');
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      if (response.statusCode != HttpStatus.ok) {
        return null;
      }
      final data = jsonDecode(await response.transform(utf8.decoder).join());
      if (data is! List) {
        return null;
      }
      _UpdateInfo? newest;
      for (final release in data.whereType<Map<String, dynamic>>()) {
        final tag = release['tag_name'];
        final assets = release['assets'];
        if (tag is! String || assets is! List) continue;
        final version = tag.replaceFirst(RegExp('^v'), '');
        final asset = assets.whereType<Map<String, dynamic>>().firstWhere(
          (item) =>
              item['name'] is String &&
              (item['name'] as String).contains('windows-x64') &&
              (item['name'] as String).endsWith('.zip'),
          orElse: () => <String, dynamic>{},
        );
        final url = asset['browser_download_url'];
        final sizeBytes = asset['size'];
        if (url is! String ||
            sizeBytes is! int ||
            sizeBytes <= 0 ||
            !_isNewer(version)) {
          continue;
        }
        if (newest == null || _isNewerThan(version, newest.version)) {
          newest = _UpdateInfo(
            version: version,
            downloadUrl: url,
            sizeBytes: sizeBytes,
          );
        }
      }
      if (newest == null) {
        return null;
      }
      return newest;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> requestFromControlPanel(_UpdateInfo info) async {
    final pending = File(
      '${requestFile.path}.${DateTime.now().microsecondsSinceEpoch}.pending',
    );
    await pending.writeAsString(
      jsonEncode({
        'version': info.version,
        'downloadUrl': info.downloadUrl,
        'sizeBytes': info.sizeBytes,
      }),
      flush: true,
    );
    if (await requestFile.exists()) await requestFile.delete();
    await pending.rename(requestFile.path);
  }

  static Future<_UpdateInfo?> takeControlPanelRequest() async {
    if (!await requestFile.exists()) return null;
    try {
      final data = jsonDecode(await requestFile.readAsString());
      await requestFile.delete();
      if (data is Map &&
          data['version'] is String &&
          data['downloadUrl'] is String &&
          data['sizeBytes'] is int) {
        return _UpdateInfo(
          version: data['version'] as String,
          downloadUrl: data['downloadUrl'] as String,
          sizeBytes: data['sizeBytes'] as int,
        );
      }
    } catch (_) {
      try {
        await requestFile.delete();
      } catch (_) {}
    }
    return null;
  }

  static Future<File> download(
    _UpdateInfo info,
    Future<void> Function(int receivedBytes) onProgress,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse(info.downloadUrl));
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Remielle/$_remielleVersion',
      );
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('download failed');
      }
      final file = File(
        '${Directory.systemTemp.path}\\remielle-${info.version}.zip',
      );
      try {
        final sink = file.openWrite();
        var received = 0;
        await onProgress(received);
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          await onProgress(received);
        }
        await sink.close();
        return file;
      } catch (_) {
        try {
          await file.delete();
        } catch (_) {}
        rethrow;
      }
    } finally {
      client.close(force: true);
    }
  }

  static Future<void> launchUpdater(File archive) async {
    final script = File(
      '${Directory.systemTemp.path}\\remielle-updater-${DateTime.now().microsecondsSinceEpoch}.ps1',
    );
    final launcher = File(
      '${Directory.systemTemp.path}\\remielle-updater-${DateTime.now().microsecondsSinceEpoch}.cmd',
    );
    await script.writeAsString(r'''
param([string]$Archive, [string]$Executable, [int]$ProcessId)
$ErrorActionPreference = 'Stop'
while (Get-Process -Id $ProcessId -ErrorAction SilentlyContinue) { Start-Sleep -Milliseconds 250 }
$root = Split-Path -Parent $Executable
$temp = Join-Path ([IO.Path]::GetTempPath()) ('remielle-update-' + [guid]::NewGuid())
$backup = $root + '.backup-' + [guid]::NewGuid()
try {
  New-Item -ItemType Directory -Force -Path $temp | Out-Null
  Expand-Archive -LiteralPath $Archive -DestinationPath $temp -Force
  $executableName = Split-Path -Leaf $Executable
  if (-not (Test-Path -LiteralPath (Join-Path $temp $executableName))) {
    throw 'The update archive does not contain the application executable.'
  }

  $samePathProcesses = Get-Process | Where-Object {
    try { $_.Path -eq $Executable } catch { $false }
  }
  $samePathProcesses | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 500
  Move-Item -LiteralPath $root -Destination $backup -Force
  Move-Item -LiteralPath $temp -Destination $root -Force
  Start-Process -FilePath $Executable -ArgumentList '--force-show' -WorkingDirectory $root -WindowStyle Normal
  Remove-Item -LiteralPath $backup -Recurse -Force -ErrorAction SilentlyContinue
} catch {
  if (Test-Path -LiteralPath $backup) {
    if (Test-Path -LiteralPath $root) {
      Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
    }
    Move-Item -LiteralPath $backup -Destination $root -Force
    Start-Process -FilePath $Executable -ArgumentList '--force-show' -WorkingDirectory $root -WindowStyle Normal -ErrorAction SilentlyContinue
  }
} finally {
  Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $Archive -Force -ErrorAction SilentlyContinue
  Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
}
''');
    String quote(String value) => '"${value.replaceAll('"', '""')}"';
    await launcher.writeAsString(
      '@echo off\r\n'
      'start "" /b powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ${quote(script.path)} ${quote(archive.path)} ${quote(Platform.resolvedExecutable)} $pid\r\n'
      'del /f /q "%~f0"\r\n',
      flush: true,
    );
    await Process.start(
      'cmd.exe',
      ['/d', '/c', launcher.path],
      mode: ProcessStartMode.detached,
      workingDirectory: Directory.systemTemp.path,
    );
  }

  static bool _isNewer(String remote) {
    return _isNewerThan(remote, _remielleVersion);
  }

  static bool _isNewerThan(String remote, String local) {
    List<int> parse(String value) => value
        .split('.')
        .map(
          (part) =>
              int.tryParse(part.replaceFirst(RegExp(r'[^0-9].*'), '')) ?? 0,
        )
        .toList();
    final a = parse(remote), b = parse(local);
    for (var i = 0; i < max(a.length, b.length); i++) {
      final av = i < a.length ? a[i] : 0, bv = i < b.length ? b[i] : 0;
      if (av != bv) return av > bv;
    }
    return false;
  }
}

class _BubbleScrollPhysics extends ClampingScrollPhysics {
  const _BubbleScrollPhysics({super.parent});

  @override
  _BubbleScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _BubbleScrollPhysics(parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final scale = (position.viewportDimension / 340).clamp(0.3, 1.0);
    return super.applyPhysicsToUserOffset(position, offset * scale);
  }
}

Future<void> main(List<String> args) async {
  final isControlPanel = args.contains('--control-panel');
  final forceShow = args.contains('--force-show');
  final isBubbleWindow = args.firstOrNull == 'multi_window';
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();

  if (isBubbleWindow) {
    final controller = await WindowController.fromCurrentEngine();
    final arguments = jsonDecode(controller.arguments) as Map<String, dynamic>;
    final bubbleHeight = (arguments['bubbleHeight'] as num).toDouble();
    await windowManager.waitUntilReadyToShow(
      WindowOptions(
        size: Size(_petBubbleWidth, bubbleHeight + _petBubbleTailHeight),
        minimumSize: const Size(
          _petBubbleWidth,
          _petBubbleMinHeight + _petBubbleTailHeight,
        ),
        backgroundColor: Colors.transparent,
        skipTaskbar: true,
        title: _bubbleWindowTitle,
        titleBarStyle: TitleBarStyle.hidden,
        alwaysOnTop: true,
      ),
      () async {
        await windowManager.setAsFrameless();
        await windowManager.setBackgroundColor(Colors.transparent);
        await windowManager.setResizable(false);
      },
    );
    runApp(
      RemielleApp(
        windowRole: PetWindowRole.bubble,
        initialBubbleHeight: bubbleHeight,
        rootWindowId: arguments['rootWindowId'] as String,
      ),
    );
    return;
  }

  if (isControlPanel) {
    const options = WindowOptions(
      size: Size(1120, 720),
      minimumSize: Size(900, 560),
      center: true,
      title: 'Remielle 控制面板',
      skipTaskbar: false,
      titleBarStyle: TitleBarStyle.normal,
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      await windowManager.show();
      await windowManager.focus();
    });
    runApp(const ControlPanelApp());
    return;
  }

  final savedLayout = await _PetWindowPositionStore.loadLayout();
  final savedPosition = savedLayout?.position;
  final savedScale = savedLayout?.scale ?? 1.0;
  final savedBubbleHeight = savedLayout?.bubbleHeight ?? _petBubbleMinHeight;
  final windowSize = Size(
    _petStageWidth * savedScale,
    _petStageHeight * savedScale,
  );
  final primaryDisplay = await screenRetriever.getPrimaryDisplay();
  final visibleSize = primaryDisplay.visibleSize ?? primaryDisplay.size;
  final positionUsable =
      !forceShow &&
      savedPosition != null &&
      savedPosition.dx + windowSize.width > 0 &&
      savedPosition.dy + windowSize.height > 0 &&
      savedPosition.dx < visibleSize.width - 40 &&
      savedPosition.dy < visibleSize.height - 40;
  final options = WindowOptions(
    size: windowSize,
    minimumSize: Size(
      _petStageWidth * _minPetScale,
      _petStageHeight * _minPetScale,
    ),
    center: !positionUsable,
    backgroundColor: Colors.transparent,
    skipTaskbar: true,
    titleBarStyle: TitleBarStyle.hidden,
    alwaysOnTop: true,
  );
  // Load and migrate persistent data before showing the transparent window.
  // A failed load must not leave an invisible input-blocking window behind.
  final panelData = await _PanelDataStore.load();
  await windowManager.waitUntilReadyToShow(options, () async {
    await windowManager.setAsFrameless();
    await windowManager.setBackgroundColor(Colors.transparent);
    await windowManager.setResizable(false);
    if (!positionUsable) {
      await windowManager.center();
    } else {
      await windowManager.setPosition(savedPosition);
    }
    await windowManager.show();
    await windowManager.focus();
  });
  runApp(
    RemielleApp(
      initialBubbleVisible: panelData.bubbleVisibleByDefault,
      initialPetScale: savedScale,
      initialBubbleHeight: savedBubbleHeight,
    ),
  );
}

class _PetWindowPositionStore {
  static File get _file {
    final localAppData = Platform.environment['LOCALAPPDATA'];
    final base = localAppData == null || localAppData.isEmpty
        ? Directory.systemTemp.path
        : localAppData;
    return File('$base\\Remielle\\pet_window.json');
  }

  static Future<_PetWindowLayout?> loadLayout() async {
    try {
      if (!await _file.exists()) return null;
      final json = jsonDecode(await _file.readAsString());
      if (json is! Map<String, dynamic>) return null;
      final x = json['x'];
      final y = json['y'];
      if (x is! num || y is! num || !x.isFinite || !y.isFinite) return null;
      final scale = json['scale'];
      final bubbleHeight = json['bubbleHeight'];
      return _PetWindowLayout(
        position: Offset(x.toDouble(), y.toDouble()),
        scale: scale is num
            ? scale.toDouble().clamp(_minPetScale, _maxPetScale)
            : 1.0,
        bubbleHeight: bubbleHeight is num
            ? max(_petBubbleMinHeight, bubbleHeight.toDouble())
            : _petBubbleMinHeight,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(
    Offset position, {
    double scale = 1.0,
    double bubbleHeight = _petBubbleMinHeight,
  }) async {
    await _file.parent.create(recursive: true);
    await _file.writeAsString(
      jsonEncode({
        'x': position.dx,
        'y': position.dy,
        'scale': scale,
        'bubbleHeight': bubbleHeight,
      }),
      flush: true,
    );
  }
}

class _PetWindowLayout {
  const _PetWindowLayout({
    required this.position,
    required this.scale,
    required this.bubbleHeight,
  });

  final Offset position;
  final double scale;
  final double bubbleHeight;
}

class RemielleApp extends StatelessWidget {
  const RemielleApp({
    super.key,
    this.windowRole = PetWindowRole.pet,
    this.peer,
    this.initialBubbleVisible = true,
    this.initialPetScale = 1.0,
    this.initialBubbleHeight = _petBubbleMinHeight,
    this.rootWindowId,
  });

  final PetWindowRole windowRole;
  final PetWindowPeer? peer;
  final bool initialBubbleVisible;
  final double initialPetScale;
  final double initialBubbleHeight;
  final String? rootWindowId;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Remielle',
    theme: _theme(),
    home: PetHome(
      windowRole: windowRole,
      peer: peer,
      initialBubbleVisible: initialBubbleVisible,
      initialPetScale: initialPetScale,
      initialBubbleHeight: initialBubbleHeight,
      rootWindowId: rootWindowId,
    ),
  );
}

enum PetWindowRole { pet, bubble }

abstract interface class PetWindowPeer {
  Future<void> invoke(String method, [dynamic arguments]);
}

class _WindowControllerPeer implements PetWindowPeer {
  _WindowControllerPeer(this.controller);

  final WindowController controller;

  @override
  Future<void> invoke(String method, [dynamic arguments]) =>
      controller.invokeMethod<void>(method, arguments);
}

ThemeData _theme() => ThemeData(
  fontFamily: _appFontFamily,
  colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xffe986a9)),
  useMaterial3: true,
);

enum _PetAnimation {
  normal,
  normalEnd,
  tap,
  longPress,
  busy,
  busyEnd,
  todoDone,
}

const _animationSizes = <String, Size>{
  'assets/animations/a.gif': Size(257, 278),
  'assets/animations/a_win.gif': Size(257, 290),
  'assets/animations/b.gif': Size(258, 285),
  'assets/animations/c.gif': Size(273, 280),
  'assets/animations/d.gif': Size(295, 279),
  'assets/animations/d_win.gif': Size(303, 298),
  'assets/animations/e.gif': Size(258, 289),
};

const _animationDurations = <String, Duration>{
  'assets/animations/a_win.gif': Duration(milliseconds: 5320),
  'assets/animations/b.gif': Duration(milliseconds: 5400),
  'assets/animations/c.gif': Duration(milliseconds: 2040),
  'assets/animations/d_win.gif': Duration(milliseconds: 1120),
  'assets/animations/e.gif': Duration(milliseconds: 5400),
};

const _animationOffsets = <String, Offset>{
  'assets/animations/d.gif': Offset(-23, 0),
  'assets/animations/d_win.gif': Offset(-21, 3),
};

const _systemChannel = MethodChannel('remielle/system');
const _caretIdleLimit = Duration(seconds: 10);
const _caretHealthCheckInterval = Duration(seconds: 3);
const _localCaretLossConfirmDelay = Duration(milliseconds: 450);

// A stale native caret state must not keep the looping busy animation alive
// indefinitely. Keyboard/focus events still drive normal transitions; this is
// only a final animation-level safety net.
const _busyAnimationSafetyLimit = Duration(seconds: 15);

Future<void> _sendPetEvent(String event) async {
  if (Platform.environment.containsKey('FLUTTER_TEST') || !Platform.isWindows) {
    return;
  }
  await _systemChannel.invokeMethod<void>('sendPetEvent', event);
}

class PetHome extends StatefulWidget {
  const PetHome({
    super.key,
    this.windowRole = PetWindowRole.pet,
    this.peer,
    this.initialBubbleVisible = true,
    this.initialPetScale = 1.0,
    this.initialBubbleHeight = _petBubbleMinHeight,
    this.rootWindowId,
  });

  final PetWindowRole windowRole;
  final PetWindowPeer? peer;
  final bool initialBubbleVisible;
  final double initialPetScale;
  final double initialBubbleHeight;
  final String? rootWindowId;

  @override
  State<PetHome> createState() => _PetHomeState();
}

class _PetHomeState extends State<PetHome> with WindowListener, TrayListener {
  static const _bubbleResizeHitHeight = 8.0;

  _PetAnimation _animation = _PetAnimation.normal;
  final _bubbleTodoController = TextEditingController();
  TodoRecurrence _bubbleTodoRecurrence = TodoRecurrence.none;
  DateTime? _bubbleTodoDueAt;
  int? _bubbleTodoReminderOffsetMinutes;
  DateTime? _bubbleTodoReminderAt;
  final _bubbleTodoFocusNode = FocusNode();
  bool _mouseThrough = false;
  bool _alwaysOnTop = true;
  Timer? _randomNormalTimer;
  Timer? _caretIdleTimer;
  Timer? _localCaretLossTimer;
  Timer? _caretHealthCheckTimer;
  StreamSubscription<FileSystemEvent>? _todoFileWatcher;
  Timer? _todoRefreshDebounce;
  Future<void> _bubbleHierarchyQueue = Future<void>.value();
  Timer? _midnightArchiveTimer;
  Timer? _allTodosCompletedDelayTimer;
  Timer? _allTodosCompletedDisplayTimer;
  Timer? _positionSaveDebounce;
  Timer? _longPressTimer;
  Timer? _animationCompletionTimer;
  Timer? _busyAnimationSafetyTimer;
  int _animationRevision = 0;
  final _random = Random();
  Offset? _pointerDownPosition;
  bool _pointerDragging = false;
  bool _longPressTriggered = false;
  bool _windowDragging = false;
  late double _petScale;
  bool _resizeCandidate = false;
  bool _resizing = false;
  double _resizeStartScale = 1.0;
  double? _resizeStartCursorY;
  bool _petResizeSampleInFlight = false;
  bool _petResizeSamplePending = false;
  late double _bubbleHeight;
  double? _temporaryBubbleHeight;
  bool _bubbleResizing = false;
  double _bubbleResizeStartHeight = _petBubbleMinHeight;
  double? _bubbleResizeStartCursorY;
  Rect? _bubbleResizeStartBounds;
  bool _bubbleResizeSampleInFlight = false;
  bool _bubbleResizeSamplePending = false;
  bool _petVisible = true;
  bool _systemCaretActive = false;
  bool _caretIdleSuppressed = false;
  bool _requestingCaretRefresh = false;
  bool _bubbleInputActive = false;
  bool _bubbleEditInputActive = false;
  bool _bubbleInputCaretLost = false;
  late bool _bubbleVisible;
  WindowController? _currentWindowController;
  PetWindowPeer? _peerWindowController;
  List<TodoEntry> _todos = const [];
  _UpdateInfo? _updateInfo;
  _UpdateStatus _updateStatus = _UpdateStatus.idle;
  int _updateDownloadedBytes = 0;
  StreamSubscription<FileSystemEvent>? _updateRequestWatcher;
  bool _takingUpdateRequest = false;
  bool _showingAllTodosCompleted = false;
  List<TodoEntry> _reminderTodos = const [];
  Timer? _reminderTimer;

  @override
  void initState() {
    super.initState();
    _petScale = widget.initialPetScale.clamp(_minPetScale, _maxPetScale);
    _bubbleHeight = max(_petBubbleMinHeight, widget.initialBubbleHeight);
    _bubbleVisible = widget.initialBubbleVisible;
    _peerWindowController = widget.peer;
    windowManager.addListener(this);
    if (widget.windowRole == PetWindowRole.bubble) {
      _bubbleTodoFocusNode.addListener(_handleBubbleInputFocus);
      _bubbleTodoController.addListener(_handleBubbleTodoTextChanged);
      unawaited(_refreshTodos());
      unawaited(_initializeTodoWatcher());
      _scheduleMidnightArchive();
      unawaited(_initializeBubbleWindow());
      return;
    }

    trayManager.addListener(this);
    unawaited(_initialize());
    _initializeCaretMonitoring();
    unawaited(_refreshTodos());
    unawaited(_initializeTodoWatcher());
    _scheduleMidnightArchive();
    unawaited(_syncTodoReminders());
    _scheduleRandomNormalEnd();
    unawaited(_checkForUpdates());
    unawaited(_initializePetWindow());
    if (Platform.isWindows && !_isFlutterTest) {
      unawaited(_consumeControlPanelUpdateRequest());
      final requestPath = _UpdateService.requestFile.path.toLowerCase();
      _updateRequestWatcher = Directory.systemTemp.watch().listen((event) {
        final destination = event is FileSystemMoveEvent
            ? event.destination?.toLowerCase()
            : null;
        if (event.path.toLowerCase() == requestPath ||
            destination == requestPath) {
          unawaited(_consumeControlPanelUpdateRequest());
        }
      }, onError: (_) {});
    }
  }

  Future<void> _initializePetWindow() async {
    if (_isFlutterTest) return;
    final current = await WindowController.fromCurrentEngine();
    await current.setWindowMethodHandler(_handlePetWindowMethod);
    final bubble = await WindowController.create(
      WindowConfiguration(
        arguments: jsonEncode({
          'rootWindowId': current.windowId,
          'bubbleHeight': _bubbleHeight,
        }),
      ),
    );
    if (!mounted) {
      await bubble.hide();
      return;
    }
    _currentWindowController = current;
    _peerWindowController = _WindowControllerPeer(bubble);
  }

  Future<void> _initializeBubbleWindow() async {
    if (_isFlutterTest) return;
    final current = await WindowController.fromCurrentEngine();
    await current.setWindowMethodHandler(_handleBubbleWindowMethod);
    _currentWindowController = current;
    _peerWindowController ??= _WindowControllerPeer(
      WindowController.fromWindowId(widget.rootWindowId!),
    );
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _peerWindowController!.invoke('bubbleReady', current.windowId);
  }

  Future<dynamic> _handlePetWindowMethod(MethodCall call) async {
    switch (call.method) {
      case 'bubbleReady':
        _peerWindowController = _WindowControllerPeer(
          WindowController.fromWindowId(call.arguments as String),
        );
        final attached = await _systemChannel.invokeMethod<bool>(
          'attachBubbleWindow',
          {'gap': _petBubbleGap},
        );
        if (attached != true) {
          throw StateError('Bubble window was not attached to the pet window.');
        }
        if (_bubbleVisible) {
          await _peerWindowController!.invoke('show');
        }
        final update = _updateInfo;
        if (update != null) {
          await _peerWindowController!.invoke('showUpdate', {
            'version': update.version,
            'downloadUrl': update.downloadUrl,
            'sizeBytes': update.sizeBytes,
          });
          await _publishUpdateState();
        }
      case 'bubbleClosed':
        if (mounted) setState(() => _bubbleVisible = false);
      case 'reminderConfirmed':
        if (mounted) setState(() => _reminderTodos = const []);
        unawaited(_refreshTodos());
      case 'bubbleHeightChanged':
        if (mounted) {
          setState(() => _bubbleHeight = (call.arguments as num).toDouble());
          unawaited(_saveWindowPosition());
        }
      case 'repositionBubble':
        await _systemChannel.invokeMethod('positionBubbleWindow');
      case 'petEvent':
        final event = call.arguments;
        if (event is String) _handlePetEvent(event);
      case 'startUpdate':
        await _downloadUpdate();
      case 'dismissUpdate':
        await _dismissUpdate();
      default:
        throw MissingPluginException(
          'Unknown pet window method: ${call.method}',
        );
    }
  }

  Future<dynamic> _handleBubbleWindowMethod(MethodCall call) async {
    switch (call.method) {
      case 'show':
        if (mounted) setState(() => _bubbleVisible = true);
        await windowManager.show();
      case 'hide':
        if (mounted) setState(() => _bubbleVisible = false);
        _bubbleTodoFocusNode.unfocus();
        await windowManager.hide();
      case 'setAlwaysOnTop':
        await windowManager.setAlwaysOnTop(call.arguments as bool);
      case 'setIgnoreMouseEvents':
        await windowManager.setIgnoreMouseEvents(
          call.arguments as bool,
          forward: true,
        );
      case 'showReminder':
        final ids = (call.arguments as List).cast<int>().toSet();
        final data = await _PanelDataStore.load();
        final wasReminderActive = _reminderTodos.isNotEmpty;
        if (mounted) {
          setState(() {
            final existingIds = _reminderTodos.map((todo) => todo.id).toSet();
            _reminderTodos = [
              ..._reminderTodos,
              ...data.todos.where(
                (todo) =>
                    ids.contains(todo.id) && !existingIds.contains(todo.id),
              ),
            ];
            _todos = List.unmodifiable(_reminderTodos);
            _showingAllTodosCompleted = false;
            _bubbleVisible = true;
          });
        }
        if (!wasReminderActive) {
          await windowManager.show();
          await windowManager.focus();
        }
      case 'showUpdate':
        final arguments = Map<String, dynamic>.from(call.arguments as Map);
        if (mounted) {
          setState(() {
            _updateInfo = _UpdateInfo(
              version: arguments['version'] as String,
              downloadUrl: arguments['downloadUrl'] as String,
              sizeBytes: arguments['sizeBytes'] as int,
            );
            _updateStatus = _UpdateStatus.available;
            _updateDownloadedBytes = 0;
            _bubbleVisible = true;
          });
        }
        await windowManager.show();
      case 'updateState':
        final arguments = Map<String, dynamic>.from(call.arguments as Map);
        if (mounted) {
          setState(() {
            _updateStatus = _UpdateStatus.values.byName(
              arguments['status'] as String,
            );
            _updateDownloadedBytes = arguments['downloadedBytes'] as int;
          });
        }
      case 'showAllCompleted':
        if (mounted) {
          setState(() {
            _showingAllTodosCompleted = true;
            _bubbleVisible = true;
          });
        }
        await windowManager.show();
      default:
        throw MissingPluginException(
          'Unknown bubble window method: ${call.method}',
        );
    }
  }

  Future<void> _consumeControlPanelUpdateRequest() async {
    if (!mounted ||
        _takingUpdateRequest ||
        _updateStatus == _UpdateStatus.downloading) {
      return;
    }
    _takingUpdateRequest = true;
    try {
      final update = await _UpdateService.takeControlPanelRequest();
      if (!mounted || update == null) return;
      setState(() {
        _updateInfo = update;
        _updateStatus = _UpdateStatus.available;
      });
      _setBubbleVisible(true);
      await _peerWindowController?.invoke('showUpdate', {
        'version': update.version,
        'downloadUrl': update.downloadUrl,
        'sizeBytes': update.sizeBytes,
      });
      if (!_petVisible) await _showPet();
      unawaited(_downloadUpdate());
    } finally {
      _takingUpdateRequest = false;
    }
  }

  Future<void> _checkForUpdates() async {
    if (!Platform.isWindows || _isFlutterTest) return;
    final update = await _UpdateService.check();
    if (!mounted || update == null) return;
    final settings = await _PanelDataStore.load();
    if (!mounted) return;
    setState(() {
      _updateInfo = update;
      _updateStatus = _UpdateStatus.available;
    });
    _setBubbleVisible(true);
    await _peerWindowController?.invoke('showUpdate', {
      'version': update.version,
      'downloadUrl': update.downloadUrl,
      'sizeBytes': update.sizeBytes,
    });
    if (settings.autoUpdate) unawaited(_downloadUpdate());
  }

  Future<void> _dismissUpdate() async {
    if (!mounted) return;
    setState(() {
      _updateStatus = _UpdateStatus.idle;
      _updateDownloadedBytes = 0;
    });
    await _publishUpdateState();
  }

  Future<void> _downloadUpdate() async {
    final update = _updateInfo;
    if (update == null || _updateStatus == _UpdateStatus.downloading) return;
    setState(() {
      _updateStatus = _UpdateStatus.downloading;
      _updateDownloadedBytes = 0;
    });
    await _publishUpdateState();
    var lastPublishedAt = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      final archive = await _UpdateService.download(update, (
        receivedBytes,
      ) async {
        if (!mounted) return;
        setState(() => _updateDownloadedBytes = receivedBytes);
        final now = DateTime.now();
        if (receivedBytes < update.sizeBytes &&
            now.difference(lastPublishedAt) <
                const Duration(milliseconds: 100)) {
          return;
        }
        lastPublishedAt = now;
        await _publishUpdateState();
      });
      if (!mounted) return;
      await _saveWindowPosition();
      await _UpdateService.launchUpdater(archive);
      exit(0);
    } catch (_) {
      if (mounted) {
        setState(() => _updateStatus = _UpdateStatus.failed);
        await _publishUpdateState();
      }
    }
  }

  Future<void> _publishUpdateState() =>
      _peerWindowController?.invoke('updateState', {
        'status': _updateStatus.name,
        'downloadedBytes': _updateDownloadedBytes,
      }) ??
      Future<void>.value();

  void _requestUpdateDownload() {
    if (widget.windowRole == PetWindowRole.bubble) {
      unawaited(_peerWindowController?.invoke('startUpdate'));
      return;
    }
    unawaited(_downloadUpdate());
  }

  void _requestUpdateDismissal() {
    if (widget.windowRole == PetWindowRole.bubble) {
      unawaited(_peerWindowController?.invoke('dismissUpdate'));
      return;
    }
    unawaited(_dismissUpdate());
  }

  Future<void> _initialize() async {
    await trayManager.setIcon('windows/runner/resources/app_icon.ico');
    await trayManager.setToolTip('Remielle 桌面宠物');
    await _refreshMenu();
  }

  Future<void> _refreshMenu() => trayManager.setContextMenu(
    Menu(
      items: [
        MenuItem(key: 'panel', label: '控制面板'),
        if (!_petVisible) MenuItem(key: 'showPet', label: '显示桌宠'),
        MenuItem.checkbox(
          key: 'through',
          label: '鼠标穿透',
          checked: _mouseThrough,
        ),
        MenuItem.checkbox(key: 'top', label: '置顶', checked: _alwaysOnTop),
        MenuItem(key: 'resetScale', label: '恢复 100% 大小'),
        MenuItem.separator(),
        MenuItem(
          key: _petVisible ? 'exitPet' : 'exitTray',
          label: _petVisible ? '退出桌宠' : '退出托盘',
        ),
      ],
    ),
  );

  @override
  void dispose() {
    unawaited(_currentWindowController?.setWindowMethodHandler(null));
    unawaited(_updateRequestWatcher?.cancel());
    _randomNormalTimer?.cancel();
    _caretIdleTimer?.cancel();
    _localCaretLossTimer?.cancel();
    _caretHealthCheckTimer?.cancel();
    _longPressTimer?.cancel();
    _animationCompletionTimer?.cancel();
    _busyAnimationSafetyTimer?.cancel();
    _todoRefreshDebounce?.cancel();
    _midnightArchiveTimer?.cancel();
    _allTodosCompletedDelayTimer?.cancel();
    _allTodosCompletedDisplayTimer?.cancel();
    _positionSaveDebounce?.cancel();
    _todoFileWatcher?.cancel();
    _bubbleTodoFocusNode.removeListener(_handleBubbleInputFocus);
    _bubbleTodoController.dispose();
    _reminderTimer?.cancel();
    _bubbleTodoFocusNode.dispose();
    windowManager.removeListener(this);
    trayManager.removeListener(this);
    super.dispose();
  }

  Future<void> _syncTodoReminders() async {
    if (widget.windowRole != PetWindowRole.pet) return;
    await _checkTodoReminders();
    await _scheduleNextReminder();
  }

  Future<void> _checkTodoReminders() async {
    final data = await _PanelDataStore.load();
    if (!mounted) return;
    final now = DateTime.now();
    final due = data.todos
        .where((todo) => shouldShowReminder(todo, now))
        .toList();
    if (due.isEmpty) return;
    final stamped = data.todos.map((todo) {
      final match = due.any((item) => item.id == todo.id);
      return match ? todo.copyWith(remindedAt: now) : todo;
    }).toList();
    await _saveBubbleTodos(data, stamped);
    if (!mounted) return;
    final wasReminderActive = _reminderTodos.isNotEmpty;
    setState(() {
      final existingIds = _reminderTodos.map((todo) => todo.id).toSet();
      _reminderTodos = [
        ..._reminderTodos,
        ...due.where((todo) => !existingIds.contains(todo.id)),
      ];
      _bubbleVisible = true;
      _showingAllTodosCompleted = false;
      _todos = List.unmodifiable(_reminderTodos);
    });
    await _peerWindowController?.invoke(
      'showReminder',
      due.map((todo) => todo.id).toList(),
    );
    if (!wasReminderActive) {
      await windowManager.show();
      await windowManager.focus();
    }
    unawaited(_scheduleNextReminder());
  }

  Future<void> _scheduleNextReminder() async {
    _reminderTimer?.cancel();
    final data = await _PanelDataStore.load();
    if (!mounted) return;
    final now = DateTime.now();
    final upcoming = data.todos
        .where((todo) => todo.reminderEnabled && todo.remindedAt == null)
        .map((todo) => todo.reminderAt ?? reminderTimeFor(todo))
        .where((time) => time.isAfter(now))
        .toList();
    if (upcoming.isEmpty) return;
    upcoming.sort();
    _reminderTimer = Timer(upcoming.first.difference(now), () {
      unawaited(_checkTodoReminders());
    });
  }

  void _handleBubbleTodoTextChanged() {
    if (mounted) setState(() {});
  }

  @override
  void onTrayIconMouseDown() =>
      // ignore: deprecated_member_use
      trayManager.popUpContextMenu(bringAppToFront: true);

  @override
  void onTrayIconRightMouseDown() =>
      // ignore: deprecated_member_use
      trayManager.popUpContextMenu(bringAppToFront: true);

  @override
  void onTrayMenuItemClick(MenuItem item) {
    switch (item.key) {
      case 'panel':
        _openPanelWindow();
      case 'through':
        _setMouseThrough(!_mouseThrough);
      case 'top':
        _setAlwaysOnTop(!_alwaysOnTop);
      case 'resetScale':
        _resetPetScale();
      case 'showPet':
        _showPet();
      case 'exitPet':
        _exitPet();
      case 'exitTray':
        _exitApplication();
    }
  }

  Future<void> _setMouseThrough(bool value) async {
    setState(() => _mouseThrough = value);
    await windowManager.setIgnoreMouseEvents(value, forward: true);
    await _peerWindowController?.invoke('setIgnoreMouseEvents', value);
    await _refreshMenu();
  }

  Future<void> _setAlwaysOnTop(bool value) async {
    setState(() => _alwaysOnTop = value);
    await windowManager.setAlwaysOnTop(value);
    await _peerWindowController?.invoke('setAlwaysOnTop', value);
    await _refreshMenu();
  }

  Future<void> _showPet() async {
    _petVisible = true;
    await windowManager.show();
    if (_bubbleVisible) {
      await _peerWindowController?.invoke('show');
    }
    await windowManager.focus();
    await _refreshMenu();
  }

  Future<void> _hidePet() async {
    await _saveWindowPosition();
    _petVisible = false;
    await _peerWindowController?.invoke('hide');
    await windowManager.hide();
    await _refreshMenu();
  }

  Future<void> _exitPet() async {
    final settings = await _PanelDataStore.load();
    if (settings.exitTrayOnPetExit) {
      await _exitApplication();
      return;
    }
    await _hidePet();
  }

  Future<void> _exitApplication() async {
    await _saveWindowPosition();
    _panelProcess?.kill();
    await trayManager.destroy();
    exit(0);
  }

  @override
  Future<void> onWindowClose() => widget.windowRole == PetWindowRole.pet
      ? _hidePet()
      : _setBubbleWindowVisible(false);

  String get _animationAsset => switch (_animation) {
    _PetAnimation.normal => 'assets/animations/a.gif',
    _PetAnimation.normalEnd => 'assets/animations/a_win.gif',
    _PetAnimation.tap => 'assets/animations/b.gif',
    _PetAnimation.longPress => 'assets/animations/e.gif',
    _PetAnimation.busy => 'assets/animations/d.gif',
    _PetAnimation.busyEnd => 'assets/animations/d_win.gif',
    _PetAnimation.todoDone => 'assets/animations/c.gif',
  };

  Size get _assetSize => _animationSizes[_animationAsset]!;

  Offset get _assetOffset => _animationOffsets[_animationAsset] ?? Offset.zero;

  double get _petWindowWidth => _petStageWidth * _petScale;

  void _setLayoutPreview({double? scale}) {
    final nextScale = (scale ?? _petScale)
        .clamp(_minPetScale, _maxPetScale)
        .toDouble();
    if (nextScale == _petScale) return;
    setState(() => _petScale = nextScale);
    if (!_isFlutterTest) unawaited(_resizePetWindow(nextScale));
  }

  Future<void> _resizePetWindow(double scale) async {
    final bounds = await windowManager.getBounds();
    final size = Size(_petStageWidth * scale, _petStageHeight * scale);
    await windowManager.setBounds(
      Rect.fromLTWH(
        bounds.left + (bounds.width - size.width) / 2,
        bounds.bottom - size.height,
        size.width,
        size.height,
      ),
    );
  }

  void _setBubbleVisible(bool visible) {
    if (!mounted || _bubbleVisible == visible) return;
    setState(() => _bubbleVisible = visible);
    if (_isFlutterTest) return;
    if (widget.windowRole == PetWindowRole.pet) {
      final peer = _peerWindowController;
      if (peer != null) {
        unawaited(peer.invoke(visible ? 'show' : 'hide'));
      }
      return;
    }
    unawaited(_setBubbleWindowVisible(visible));
  }

  Future<void> _setBubbleWindowVisible(bool visible) async {
    if (visible) {
      await windowManager.show();
      return;
    }
    _bubbleTodoFocusNode.unfocus();
    await windowManager.hide();
    await _peerWindowController!.invoke('bubbleClosed');
  }

  void _resetPetScale() => _setLayoutPreview(scale: 1.0);

  Future<void> _samplePetResizeCursor() async {
    if (!_resizing || !mounted) return;
    if (_petResizeSampleInFlight) {
      _petResizeSamplePending = true;
      return;
    }
    _petResizeSampleInFlight = true;
    try {
      final cursor = await screenRetriever.getCursorScreenPoint();
      if (!_resizing || !mounted) return;
      _resizeStartCursorY ??= cursor.dy;
      final scale =
          _resizeStartScale -
          (cursor.dy - _resizeStartCursorY!) * _petScalePerDragPixel;
      final nextScale = scale.clamp(_minPetScale, _maxPetScale).toDouble();
      if (nextScale != _petScale) {
        setState(() => _petScale = nextScale);
        await _resizePetWindow(nextScale);
      }
    } finally {
      _petResizeSampleInFlight = false;
      if (_petResizeSamplePending && _resizing && mounted) {
        _petResizeSamplePending = false;
        unawaited(_samplePetResizeCursor());
      }
    }
  }

  void _beginBubbleResize(PointerDownEvent event) {
    if (event.buttons != kPrimaryMouseButton) return;
    if (event.localPosition.dy > _bubbleResizeHitHeight) return;
    _bubbleResizing = true;
    _bubbleResizeStartHeight = _bubbleHeight;
    _bubbleResizeStartCursorY = null;
    _bubbleResizeStartBounds = null;
    _bubbleResizeSamplePending = false;
    unawaited(_prepareBubbleResize());
  }

  Future<void> _prepareBubbleResize() async {
    final values = await Future.wait([
      screenRetriever.getCursorScreenPoint(),
      windowManager.getBounds(),
    ]);
    if (!_bubbleResizing || !mounted) return;
    _bubbleResizeStartCursorY = (values[0] as Offset).dy;
    _bubbleResizeStartBounds = values[1] as Rect;
  }

  void _updateBubbleResize(PointerMoveEvent event) {
    if (!_bubbleResizing) return;
    _bubbleResizeSamplePending = true;
    if (_bubbleResizeSampleInFlight) return;
    unawaited(_sampleBubbleResize());
  }

  Future<void> _sampleBubbleResize() async {
    _bubbleResizeSampleInFlight = true;
    try {
      while (_bubbleResizing && mounted && _bubbleResizeSamplePending) {
        _bubbleResizeSamplePending = false;
        final cursor = await screenRetriever.getCursorScreenPoint();
        if (!_bubbleResizing || !mounted) return;
        await _applyBubbleResizeCursor(cursor.dy);
      }
    } finally {
      _bubbleResizeSampleInFlight = false;
    }
  }

  Future<void> _applyBubbleResizeCursor(double cursorY) async {
    final startCursorY = _bubbleResizeStartCursorY;
    final bounds = _bubbleResizeStartBounds;
    if (startCursorY == null ||
        bounds == null ||
        !_bubbleResizing ||
        !mounted) {
      return;
    }
    final height = max(
      _petBubbleMinHeight,
      _bubbleResizeStartHeight + (startCursorY - cursorY),
    ).toDouble();
    if (height == _bubbleHeight) return;
    setState(() => _bubbleHeight = height);
    final windowHeight = height + _petBubbleTailHeight;
    await windowManager.setBounds(
      Rect.fromLTWH(
        bounds.left,
        bounds.bottom - windowHeight,
        _petBubbleWidth,
        windowHeight,
      ),
    );
  }

  void _endBubbleResize() {
    if (!_bubbleResizing) return;
    _bubbleResizing = false;
    _bubbleResizeSamplePending = false;
    _bubbleResizeStartBounds = null;
    _bubbleResizeStartCursorY = null;
    unawaited(
      _peerWindowController!.invoke('bubbleHeightChanged', _bubbleHeight),
    );
  }

  Future<void> _refreshTodos() async {
    final data = await _PanelDataStore.load();
    if (!mounted) return;
    final now = DateTime.now();
    final visibleTodos = _reminderTodos.isEmpty
        ? visibleBubbleTodos(data.todos, now)
        : data.todos
              .where(
                (todo) =>
                    _reminderTodos.any((reminder) => reminder.id == todo.id),
              )
              .toList();
    final next = List<TodoEntry>.unmodifiable(visibleTodos);
    if (_todos.length == next.length &&
        _todos.asMap().entries.every(
          (entry) =>
              entry.value.id == next[entry.key].id &&
              entry.value.title == next[entry.key].title &&
              entry.value.completedAt == next[entry.key].completedAt &&
              jsonEncode(
                    entry.value.subtasks.map((item) => item.toJson()).toList(),
                  ) ==
                  jsonEncode(
                    next[entry.key].subtasks
                        .map((item) => item.toJson())
                        .toList(),
                  ),
        )) {
      return;
    }
    setState(() => _todos = next);
  }

  void _scheduleMidnightArchive() {
    _midnightArchiveTimer?.cancel();
    _midnightArchiveTimer = Timer(_timeUntilNextMidnight(DateTime.now()), () {
      unawaited(_refreshTodos());
      _scheduleMidnightArchive();
    });
  }

  Future<void> _saveBubbleTodos(
    _PanelData current,
    List<TodoEntry> todos,
  ) async {
    final committed = await _PanelDataStore.mergeAndSave(
      base: current,
      desired: _PanelData(
        todos: List.unmodifiable(todos),
        launchAtStartup: current.launchAtStartup,
        exitTrayOnPetExit: current.exitTrayOnPetExit,
        skipTodoDeleteConfirmation: current.skipTodoDeleteConfirmation,
        bubbleVisibleByDefault: current.bubbleVisibleByDefault,
        autoUpdate: current.autoUpdate,
      ),
    );
    if (mounted) {
      final now = DateTime.now();
      setState(() {
        final visibleTodos = visibleBubbleTodos(committed.todos, now);
        _todos = List.unmodifiable(visibleTodos);
      });
    }
  }

  Future<void> _addBubbleTodo() async {
    final title = _bubbleTodoController.text.trim();
    if (title.isEmpty) {
      _bubbleTodoFocusNode.unfocus();
      return;
    }
    final now = DateTime.now();
    final recurrence = _bubbleTodoRecurrence;
    final dueAt = _bubbleTodoDueAt;
    final reminderOffsetMinutes = _bubbleTodoReminderOffsetMinutes;
    final reminderAt = _bubbleTodoReminderAt;
    final committed = await _PanelDataStore.update((latest) {
      final nextId =
          latest.todos.fold<int>(0, (maxId, todo) => max(maxId, todo.id)) + 1;
      final created = TodoEntry(
        id: nextId,
        title: title,
        createdAt: now,
        recurrence: recurrence,
        dueAt: dueAt,
        dueAtSource: recurrence == TodoRecurrence.none
            ? TodoDueAtSource.user
            : TodoDueAtSource.recurrence,
        reminderEnabled: reminderOffsetMinutes != null,
        reminderOffsetMinutes: reminderOffsetMinutes,
        reminderAt: reminderAt,
        recurrenceSeriesId: recurrence == TodoRecurrence.none
            ? null
            : nextId.toString(),
      );
      return latest.copyWith(todos: [...latest.todos, created]);
    });
    if (mounted) {
      setState(
        () => _todos = List.unmodifiable(
          visibleBubbleTodos(committed.todos, now),
        ),
      );
    }
    _bubbleTodoController.clear();
    _bubbleTodoRecurrence = TodoRecurrence.none;
    _bubbleTodoDueAt = null;
    _bubbleTodoReminderOffsetMinutes = null;
    _bubbleTodoReminderAt = null;
    _bubbleTodoFocusNode.unfocus();
  }

  Future<void> _pickBubbleTodoDueDate() async {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1, 23, 59);
    final picked = await _showBubbleDateTimePicker(
      context: context,
      initialDateTime: _bubbleTodoDueAt ?? tomorrow,
      showTime: false,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _bubbleTodoDueAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        23,
        59,
        59,
      );
    });
  }

  Future<DateTime?> _showBubbleDateTimePicker({
    required BuildContext context,
    required DateTime initialDateTime,
    required DateTime firstDate,
    required DateTime lastDate,
    bool showTime = true,
  }) async {
    if (_isFlutterTest || widget.windowRole != PetWindowRole.bubble) {
      return showBubbleDateTimePicker(
        context: context,
        initialDateTime: initialDateTime,
        firstDate: firstDate,
        lastDate: lastDate,
        showTime: showTime,
      );
    }

    final originalSize = await windowManager.getSize();
    final originalBubbleHeight = _bubbleHeight;
    // The native window includes the tail, while the date picker margins do not.
    final pickerMinHeight = showTime
        ? _bubbleDatePickerMinHeight
        : _bubbleDatePickerDateOnlyMinHeight;
    final requiredWindowHeight =
        pickerMinHeight +
        _bubbleDatePickerWindowPadding * 2 +
        _petBubbleTailHeight;
    final expandedWindowHeight = max(originalSize.height, requiredWindowHeight);
    final expanded = expandedWindowHeight > originalSize.height;
    if (expanded) {
      setState(
        () => _temporaryBubbleHeight =
            expandedWindowHeight - _petBubbleTailHeight,
      );
      await WidgetsBinding.instance.endOfFrame;
      await windowManager.setSize(
        Size(originalSize.width, expandedWindowHeight),
      );
      await _peerWindowController!.invoke('repositionBubble');
      await WidgetsBinding.instance.endOfFrame;
    }

    if (!context.mounted) return null;
    try {
      return await showBubbleDateTimePicker(
        context: context,
        initialDateTime: initialDateTime,
        firstDate: firstDate,
        lastDate: lastDate,
        showTime: showTime,
      );
    } finally {
      if (expanded) {
        await windowManager.setSize(originalSize);
        await _peerWindowController!.invoke('repositionBubble');
        if (mounted) {
          setState(() {
            _temporaryBubbleHeight = null;
            _bubbleHeight = originalBubbleHeight;
          });
        }
        await WidgetsBinding.instance.endOfFrame;
      }
    }
  }

  Future<void> _setBubbleDraftReminder(String value) async {
    final now = DateTime.now();
    DateTime? at;
    if (value == 'later') {
      at = DateTime(now.year, now.month, now.day, now.hour + 3);
    } else if (value == 'tomorrow') {
      final date = now.add(const Duration(days: 1));
      at = DateTime(date.year, date.month, date.day, 9);
    } else if (value == 'nextWeek') {
      final date = now.add(Duration(days: 8 - now.weekday));
      at = DateTime(date.year, date.month, date.day, 9);
    } else if (value == 'custom') {
      final picked = await _pickBubbleReminderDateTime(now);
      if (picked == null || !mounted) return;
      at = picked;
    }
    if (at == null) return;
    setState(() {
      _bubbleTodoReminderAt = at;
      _bubbleTodoReminderOffsetMinutes = 0;
    });
  }

  void _setBubbleDraftRecurrence(TodoRecurrence value) {
    setState(() {
      _bubbleTodoRecurrence = value;
      if (value != TodoRecurrence.none && _bubbleTodoDueAt == null) {
        _bubbleTodoDueAt = _defaultTodoDueDate(DateTime.now(), value);
      }
    });
  }

  Future<void> _toggleBubbleTodo(TodoEntry todo) async {
    final current = await _PanelDataStore.load();
    final todos = List<TodoEntry>.of(current.todos);
    final index = todos.indexWhere((item) => item.id == todo.id);
    if (index < 0) return;
    final completing = todos[index].completedAt == null;
    if (completing) {
      completeTodoAndGenerateNext(todos, todo.id, DateTime.now());
    } else {
      restoreTodoAndRemoveGeneratedNext(todos, todo.id);
    }
    await _saveBubbleTodos(current, todos);
    if (completing && mounted) {
      _playAnimation(_PetAnimation.todoDone);
      if (_todayTodosAreCompleted(todos)) {
        _scheduleAllTodosCompletedCelebration();
      }
    }
  }

  Future<DateTime?> _pickBubbleReminderDateTime(DateTime now) async {
    final picked = await _showBubbleDateTimePicker(
      context: context,
      initialDateTime: now.add(const Duration(hours: 1)),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return null;
    if (picked.isBefore(DateTime.now())) await _showPastReminderWarning();
    return picked;
  }

  Future<void> _showPastReminderWarning() => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: const Text('提醒时间已过'),
      content: const Text('填写的提醒时间早于当前时间。'),
      actions: [
        FilledButton(
          key: const ValueKey('past-reminder-confirm-button'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('确认'),
        ),
      ],
    ),
  );

  Future<void> _addBubbleSubtask(TodoEntry todo, String title) async {
    final value = title.trim();
    if (value.isEmpty) return;
    final current = await _PanelDataStore.load();
    final todos = List<TodoEntry>.of(current.todos);
    final index = todos.indexWhere((item) => item.id == todo.id);
    if (index < 0 || todos[index].completedAt != null) return;
    todos[index] = todos[index].copyWith(
      subtasks: [
        ...todos[index].subtasks,
        TodoSubtask.create().copyWith(title: value),
      ],
      nextTodoUserModified: todos[index].generatedFromTodoId != null
          ? true
          : todos[index].nextTodoUserModified,
    );
    await _saveBubbleTodos(current, todos);
  }

  Future<void> _toggleBubbleSubtask(TodoEntry todo, TodoSubtask subtask) async {
    final current = await _PanelDataStore.load();
    final todos = List<TodoEntry>.of(current.todos);
    final index = todos.indexWhere((item) => item.id == todo.id);
    if (index < 0 || todos[index].completedAt != null) return;
    todos[index] = todos[index].copyWith(
      subtasks: todos[index].subtasks
          .map(
            (item) => item.id == subtask.id
                ? item.copyWith(isCompleted: !item.isCompleted)
                : item,
          )
          .toList(),
      nextTodoUserModified: todos[index].generatedFromTodoId != null
          ? true
          : todos[index].nextTodoUserModified,
    );
    await _saveBubbleTodos(current, todos);
  }

  Future<void> _renameBubbleSubtask(
    TodoEntry todo,
    TodoSubtask subtask,
    String title,
  ) async {
    final value = title.trim();
    if (value.isEmpty) return;
    final current = await _PanelDataStore.load();
    final todos = List<TodoEntry>.of(current.todos);
    final index = todos.indexWhere((item) => item.id == todo.id);
    if (index < 0) return;
    todos[index] = todos[index].copyWith(
      subtasks: todos[index].subtasks
          .map(
            (item) =>
                item.id == subtask.id ? item.copyWith(title: value) : item,
          )
          .toList(),
      nextTodoUserModified: todos[index].generatedFromTodoId != null
          ? true
          : todos[index].nextTodoUserModified,
    );
    await _saveBubbleTodos(current, todos);
  }

  Future<void> _deleteBubbleSubtask(TodoEntry todo, TodoSubtask subtask) async {
    final current = await _PanelDataStore.load();
    final todos = List<TodoEntry>.of(current.todos);
    final index = todos.indexWhere((item) => item.id == todo.id);
    if (index < 0) return;
    todos[index] = todos[index].copyWith(
      subtasks: todos[index].subtasks
          .where((item) => item.id != subtask.id)
          .toList(),
      nextTodoUserModified: todos[index].generatedFromTodoId != null
          ? true
          : todos[index].nextTodoUserModified,
    );
    await _saveBubbleTodos(current, todos);
  }

  Future<void> _makeBubbleSubtask(
    TodoEntry dragged,
    TodoEntry target, {
    String? targetSubtaskId,
    bool after = false,
  }) async {
    if (dragged.id == target.id || target.completedAt != null) return;
    final current = await _PanelDataStore.load();
    final todos = List<TodoEntry>.of(current.todos);
    final source = todos.indexWhere((item) => item.id == dragged.id);
    final destination = todos.indexWhere((item) => item.id == target.id);
    if (source < 0 || destination < 0) return;
    final moved = [
      TodoSubtask.fromTodo(todos[source]),
      ...todos[source].subtasks,
    ];
    final targetTodo = todos[destination];
    final targetSubtasks = List<TodoSubtask>.of(targetTodo.subtasks);
    var insertionIndex = 0;
    if (targetSubtaskId != null) {
      final targetSubtaskIndex = targetSubtasks.indexWhere(
        (item) => item.id == targetSubtaskId,
      );
      if (targetSubtaskIndex < 0) return;
      insertionIndex = targetSubtaskIndex + (after ? 1 : 0);
    }
    targetSubtasks.insertAll(insertionIndex, moved);
    final updatedTarget = targetTodo.copyWith(
      subtasks: targetSubtasks,
      nextTodoUserModified: targetTodo.generatedFromTodoId != null
          ? true
          : targetTodo.nextTodoUserModified,
    );
    todos.removeAt(source);
    final targetAfterRemoval = todos.indexWhere((item) => item.id == target.id);
    if (targetAfterRemoval < 0) return;
    todos[targetAfterRemoval] = updatedTarget;
    await _saveBubbleTodos(current, todos);
  }

  Future<void> _promoteBubbleSubtask(
    TodoSubtaskDragData drag,
    TodoEntry target,
    bool after,
  ) async {
    final current = await _PanelDataStore.load();
    final todos = List<TodoEntry>.of(current.todos);
    if (!promoteTodoSubtask(
      todos,
      drag,
      targetTodoId: target.id,
      after: after,
      newTodoId: DateTime.now().microsecondsSinceEpoch,
      allowSameParent: true,
    )) {
      return;
    }
    await _saveBubbleTodos(current, todos);
  }

  Future<void> _moveBubbleSubtask(
    TodoSubtaskDragData drag, {
    required int targetParentId,
    String? targetSubtaskId,
    bool after = false,
  }) async {
    final operation = _bubbleHierarchyQueue.then((_) async {
      final current = await _PanelDataStore.load();
      final todos = List<TodoEntry>.of(current.todos);
      if (!moveTodoSubtask(
        todos,
        drag,
        targetParentId: targetParentId,
        targetSubtaskId: targetSubtaskId,
        after: after,
      )) {
        return;
      }
      await _saveBubbleTodos(current, todos);
    });
    _bubbleHierarchyQueue = operation;
    try {
      await operation;
    } finally {
      if (identical(_bubbleHierarchyQueue, operation)) {
        _bubbleHierarchyQueue = Future<void>.value();
      }
    }
  }

  Future<void> _setBubbleTodoRecurrence(
    TodoEntry todo,
    TodoRecurrence recurrence,
  ) async {
    final current = await _PanelDataStore.load();
    final todos = List<TodoEntry>.of(current.todos);
    final index = todos.indexWhere((item) => item.id == todo.id);
    if (index < 0) return;
    todos[index] = todos[index].copyWith(
      recurrence: recurrence,
      dueAt: recurrence == TodoRecurrence.none
          ? null
          : (todos[index].dueAt ??
                _defaultTodoDueDate(DateTime.now(), recurrence)),
      clearDueAt:
          recurrence == TodoRecurrence.none &&
          todos[index].dueAtSource == TodoDueAtSource.recurrence,
      dueAtSource: recurrence == TodoRecurrence.none
          ? TodoDueAtSource.user
          : (todos[index].dueAt == null
                ? TodoDueAtSource.recurrence
                : todos[index].dueAtSource),
      nextTodoUserModified: todos[index].generatedFromTodoId != null
          ? true
          : todos[index].nextTodoUserModified,
    );
    await _saveBubbleTodos(current, todos);
  }

  void _scheduleAllTodosCompletedCelebration() {
    _allTodosCompletedDelayTimer?.cancel();
    _allTodosCompletedDisplayTimer?.cancel();
    if (_showingAllTodosCompleted && mounted) {
      setState(() => _showingAllTodosCompleted = false);
    }
    _allTodosCompletedDelayTimer = Timer(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() {
        _showingAllTodosCompleted = true;
      });
      _setBubbleVisible(true);
      if (widget.windowRole == PetWindowRole.pet) {
        unawaited(_peerWindowController?.invoke('showAllCompleted'));
      }
      _allTodosCompletedDisplayTimer = Timer(const Duration(seconds: 5), () {
        if (!mounted) return;
        setState(() => _showingAllTodosCompleted = false);
      });
    });
  }

  Future<void> _reorderBubbleTodo(
    TodoEntry dragged,
    TodoEntry target,
    bool placeAfter,
  ) async {
    final current = await _PanelDataStore.load();
    final items = visibleBubbleTodos(current.todos, DateTime.now());
    final from = items.indexWhere((todo) => todo.id == dragged.id);
    if (from < 0 || dragged.id == target.id) return;
    final item = items.removeAt(from);
    final targetIndex = items.indexWhere((todo) => todo.id == target.id);
    if (targetIndex < 0) return;
    items.insert(targetIndex + (placeAfter ? 1 : 0), item);
    final day = DateTime.now();
    final updates = <int, TodoEntry>{};
    for (var i = 0; i < items.length; i++) {
      updates[items[i].id] = items[i].copyWith(
        sortOrder: DateTime(day.year, day.month, day.day, 12, i),
        nextTodoUserModified: items[i].generatedFromTodoId != null
            ? true
            : items[i].nextTodoUserModified,
      );
    }
    final todos = current.todos
        .map((todo) => updates[todo.id] ?? todo)
        .toList();
    await _saveBubbleTodos(current, todos);
  }

  Future<void> _showBubbleTodoMenu(
    TodoEntry todo,
    Offset globalPosition,
    VoidCallback onEdit,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final position = overlay.globalToLocal(globalPosition);
    final selected = await showMenu<String>(
      context: context,
      color: Colors.white,
      elevation: 0,
      shape: _menuShape,
      position: RelativeRect.fromSize(
        Rect.fromLTWH(position.dx, position.dy, 0, 0),
        overlay.size,
      ),
      items: [
        if (todo.completedAt == null)
          const PopupMenuItem(
            value: 'recurrence',
            height: 25,
            child: Text('循环', style: _menuTextStyle),
          ),
        if (todo.completedAt == null)
          const PopupMenuItem(
            value: 'dueDate',
            height: 25,
            child: Text('截止日期', style: _menuTextStyle),
          ),
        if (todo.completedAt == null)
          const PopupMenuItem(
            value: 'reminder',
            height: 25,
            child: Text('提醒', style: _menuTextStyle),
          ),
        if (todo.completedAt == null)
          const PopupMenuItem(
            value: 'edit',
            height: 25,
            child: Text('编辑', style: _menuTextStyle),
          ),
        const PopupMenuItem(
          value: 'delete',
          height: 25,
          child: Text('删除', style: _menuTextStyle),
        ),
      ],
    );
    if (!mounted) return;
    if (selected == 'edit') onEdit();
    if (selected == 'recurrence') {
      if (!mounted) return;
      final value = await showMenu<TodoRecurrence>(
        context: context,
        color: Colors.white,
        elevation: 0,
        shape: _menuShape,
        position: RelativeRect.fromLTRB(
          position.dx,
          position.dy,
          position.dx,
          position.dy,
        ),
        items: TodoRecurrence.values
            .where(
              (item) =>
                  item != TodoRecurrence.none ||
                  todo.recurrence != TodoRecurrence.none,
            )
            .map(
              (item) => PopupMenuItem(
                value: item,
                height: 25,
                child: Text(todoRecurrenceLabel(item), style: _menuTextStyle),
              ),
            )
            .toList(),
      );
      if (value != null) await _setBubbleTodoRecurrence(todo, value);
    }
    if (selected == 'dueDate') {
      if (!mounted) return;
      final value = await showMenu<String>(
        context: context,
        color: Colors.white,
        elevation: 0,
        shape: _menuShape,
        position: RelativeRect.fromLTRB(
          position.dx,
          position.dy,
          position.dx,
          position.dy,
        ),
        items: const [
          PopupMenuItem(
            value: 'today',
            height: 25,
            child: Text('今天', style: _menuTextStyle),
          ),
          PopupMenuItem(
            value: 'tomorrow',
            height: 25,
            child: Text('明天', style: _menuTextStyle),
          ),
          PopupMenuItem(
            value: 'nextWeek',
            height: 25,
            child: Text('下周', style: _menuTextStyle),
          ),
          PopupMenuItem(
            value: 'custom',
            height: 25,
            child: Text('自定义日期', style: _menuTextStyle),
          ),
        ],
      );
      if (value != null) await _setBubbleTodoDueDate(todo, value);
    }
    if (selected == 'reminder') {
      if (!mounted) return;
      final value = await showMenu<String>(
        context: context,
        color: Colors.white,
        elevation: 0,
        shape: _menuShape,
        position: RelativeRect.fromLTRB(
          position.dx,
          position.dy,
          position.dx,
          position.dy,
        ),
        items: [
          PopupMenuItem(
            value: 'later',
            height: 25,
            child: Text(
              '今天晚些时候（${_bubbleLaterReminderLabel(DateTime.now())}）',
              style: _menuTextStyle,
            ),
          ),
          PopupMenuItem(
            value: 'tomorrow',
            height: 25,
            child: Text('明天 9:00', style: _menuTextStyle),
          ),
          PopupMenuItem(
            value: 'nextWeek',
            height: 25,
            child: Text('下周 9:00', style: _menuTextStyle),
          ),
          PopupMenuItem(
            value: 'custom',
            height: 25,
            child: Text('自定义日期和时间', style: _menuTextStyle),
          ),
        ],
      );
      if (value != null) await _setBubbleTodoReminder(todo, value);
    }
    if (selected == 'delete') await _deleteBubbleTodo(todo);
  }

  Future<void> _setBubbleTodoDueDate(TodoEntry todo, String value) async {
    final now = DateTime.now();
    DateTime date = switch (value) {
      'tomorrow' => now.add(const Duration(days: 1)),
      'nextWeek' => now.add(const Duration(days: 7)),
      _ => now,
    };
    if (value == 'custom') {
      if (!mounted) return;
      final picked = await _showBubbleDateTimePicker(
        context: context,
        initialDateTime: todo.dueAt ?? now.add(const Duration(days: 1)),
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
        showTime: false,
      );
      if (picked == null || !mounted) return;
      date = DateTime(picked.year, picked.month, picked.day, 23, 59, 59);
    }
    final current = await _PanelDataStore.load();
    final todos = List<TodoEntry>.of(current.todos);
    final index = todos.indexWhere((item) => item.id == todo.id);
    if (index < 0) return;
    todos[index] = todos[index].copyWith(
      dueAt: value == 'custom' ? date : _endOfDay(date),
      dueAtSource: TodoDueAtSource.user,
      clearRemindedAt: true,
      nextTodoUserModified: todos[index].generatedFromTodoId != null,
    );
    await _saveBubbleTodos(current, todos);
  }

  Future<void> _setBubbleTodoReminder(TodoEntry todo, String value) async {
    final now = DateTime.now();
    DateTime? at;
    if (value == 'later') {
      at = DateTime(now.year, now.month, now.day, now.hour + 3);
    }
    if (value == 'tomorrow') {
      final date = now.add(const Duration(days: 1));
      at = DateTime(date.year, date.month, date.day, 9);
    }
    if (value == 'nextWeek') {
      final date = now.add(Duration(days: 8 - now.weekday));
      at = DateTime(date.year, date.month, date.day, 9);
    }
    if (value == 'custom') {
      final picked = await _pickBubbleReminderDateTime(now);
      if (picked == null || !mounted) return;
      at = picked;
    }
    if (at == null) return;
    final current = await _PanelDataStore.load();
    final todos = List<TodoEntry>.of(current.todos);
    final index = todos.indexWhere((item) => item.id == todo.id);
    if (index < 0) return;
    todos[index] = todos[index].copyWith(
      reminderEnabled: true,
      reminderOffsetMinutes: 0,
      reminderAt: at,
      clearRemindedAt: true,
    );
    await _saveBubbleTodos(current, todos);
  }

  Future<void> _renameBubbleTodo(TodoEntry todo, String title) async {
    final value = title.trim();
    if (value.isEmpty) return;
    final current = await _PanelDataStore.load();
    final todos = List<TodoEntry>.of(current.todos);
    final index = todos.indexWhere((item) => item.id == todo.id);
    if (index < 0) return;
    todos[index] = todos[index].copyWith(
      title: value,
      nextTodoUserModified: todos[index].generatedFromTodoId != null
          ? true
          : todos[index].nextTodoUserModified,
    );
    await _saveBubbleTodos(current, todos);
  }

  void _handleBubbleEditFocus(bool active) {
    if (!mounted) return;
    _bubbleEditInputActive = active;
    if (active) {
      _caretIdleTimer?.cancel();
      _caretIdleTimer = null;
      _localCaretLossTimer?.cancel();
      _localCaretLossTimer = null;
      _systemCaretActive = false;
      _caretIdleSuppressed = true;
      _bubbleInputCaretLost = false;
      if (!_windowDragging && _animation != _PetAnimation.busy) {
        _playAnimation(_PetAnimation.busy);
      }
    } else if (!_bubbleInputActive && !_systemCaretActive && !_windowDragging) {
      _localCaretLossTimer?.cancel();
      _bubbleInputCaretLost = false;
      _playAnimation(_PetAnimation.busyEnd);
      unawaited(_requestCaretStateRefresh());
    }
  }

  Future<void> _deleteBubbleTodo(TodoEntry todo) async {
    final current = await _PanelDataStore.load();
    if (!mounted) return;
    if (!current.skipTodoDeleteConfirmation) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => _DeleteTodoDialog(
          title: todo.title,
          onCancelled: () => Navigator.of(context).pop(false),
          onConfirmed: () => Navigator.of(context).pop(true),
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final latest = await _PanelDataStore.load();
    final deletingIncomplete = latest.todos.any(
      (item) => item.id == todo.id && item.completedAt == null,
    );
    final seriesId = todo.recurrenceSeriesId;
    final todos = List<TodoEntry>.of(latest.todos)
      ..removeWhere(
        (item) =>
            item.id == todo.id ||
            (seriesId != null && item.recurrenceSeriesId == seriesId),
      );
    await _saveBubbleTodos(latest, todos);
    if (deletingIncomplete && _allTodosAreCompleted(todos) && mounted) {
      _playAnimation(_PetAnimation.todoDone);
      _scheduleAllTodosCompletedCelebration();
    }
  }

  void _initializeCaretMonitoring() {
    if (!Platform.isWindows) return;
    _systemChannel.setMethodCallHandler(_handleSystemEvent);
    unawaited(_requestCaretStateRefresh());
    _caretHealthCheckTimer = Timer.periodic(
      _caretHealthCheckInterval,
      (_) => unawaited(_requestCaretStateRefresh()),
    );
  }

  Future<void> _requestCaretStateRefresh() async {
    if (!mounted || _requestingCaretRefresh || _bubbleEditInputActive) return;
    _requestingCaretRefresh = true;
    try {
      await _systemChannel.invokeMethod<void>('requestCaretStateRefresh');
    } on MissingPluginException {
      // Widget tests and non-Windows runners do not provide the native channel.
    } on PlatformException {
      // The next health check retries transient native channel failures.
    } finally {
      _requestingCaretRefresh = false;
    }
  }

  Future<void> _initializeTodoWatcher() async {
    if (_isFlutterTest) return;
    final file = _PanelDataStore._file;
    await file.parent.create(recursive: true);
    _todoFileWatcher = file.parent.watch().listen((event) {
      if (!event.path.toLowerCase().endsWith('control_panel.json')) return;
      _todoRefreshDebounce?.cancel();
      _todoRefreshDebounce = Timer(const Duration(milliseconds: 100), () {
        unawaited(_refreshTodos());
        unawaited(_syncTodoReminders());
      });
    });
  }

  Future<void> _handleSystemEvent(MethodCall call) async {
    switch (call.method) {
      case 'caretStateChanged':
        _handleCaretState(call.arguments == true);
      case 'keyboardActivity':
        _handleKeyboardActivity();
      case 'petEvent':
        final event = call.arguments;
        if (event is String) _handlePetEvent(event);
    }
  }

  void _handleBubbleInputFocus() {
    if (!mounted) return;
    final active = _bubbleTodoFocusNode.hasFocus;
    if (active == _bubbleInputActive) return;
    _bubbleInputActive = active;
    if (active) {
      _localCaretLossTimer?.cancel();
      _bubbleInputCaretLost = false;
      if (!_windowDragging && _animation != _PetAnimation.busy) {
        _playAnimation(_PetAnimation.busy);
      }
    } else if (!_bubbleEditInputActive &&
        !_systemCaretActive &&
        !_windowDragging) {
      _localCaretLossTimer?.cancel();
      _bubbleInputCaretLost = false;
      _playAnimation(_PetAnimation.busyEnd);
    }
  }

  void _handleCaretState(bool active) {
    if (!mounted) return;
    if (_bubbleEditInputActive) return;
    if (!active) {
      _caretIdleTimer?.cancel();
      _caretIdleTimer = null;
      if (_bubbleInputActive || _bubbleEditInputActive) {
        if (_bubbleInputCaretLost) {
          return;
        }
        _confirmLocalCaretLossLater();
        return;
      }
      if (!_systemCaretActive) return;
      _systemCaretActive = false;
      final wasIdleSuppressed = _caretIdleSuppressed;
      _caretIdleSuppressed = false;
      if (!wasIdleSuppressed &&
          !_bubbleInputActive &&
          !_bubbleEditInputActive &&
          !_windowDragging) {
        _playAnimation(_PetAnimation.busyEnd);
      }
      return;
    }
    _localCaretLossTimer?.cancel();
    _bubbleInputCaretLost = false;
    if (_systemCaretActive) return;
    _systemCaretActive = true;
    _caretIdleSuppressed = false;
    _resetCaretIdleTimer();
    if (!_windowDragging && _animation != _PetAnimation.busy) {
      _playAnimation(_PetAnimation.busy);
    }
  }

  void _confirmLocalCaretLossLater() {
    if (_localCaretLossTimer?.isActive ?? false) {
      return;
    }
    _localCaretLossTimer = Timer(_localCaretLossConfirmDelay, () {
      _localCaretLossTimer = null;
      if (!mounted || (!_bubbleInputActive && !_bubbleEditInputActive)) {
        return;
      }
      _bubbleInputCaretLost = true;
      _systemCaretActive = false;
      _caretIdleSuppressed = false;
      _playAnimation(_PetAnimation.busyEnd);
    });
  }

  void _handleKeyboardActivity() {
    if (!mounted || !_systemCaretActive) return;
    _caretIdleSuppressed = false;
    _resetCaretIdleTimer();
    if (!_windowDragging && _animation != _PetAnimation.busy) {
      _playAnimation(_PetAnimation.busy);
    }
  }

  void _resetCaretIdleTimer() {
    _caretIdleTimer?.cancel();
    _caretIdleTimer = Timer(_caretIdleLimit, () {
      if (!mounted || !_systemCaretActive || _windowDragging) return;
      _caretIdleSuppressed = true;
      _playAnimation(_PetAnimation.busyEnd);
    });
  }

  void _scheduleRandomNormalEnd() {
    _randomNormalTimer?.cancel();
    final delay = Duration(seconds: 20 + _random.nextInt(21));
    _randomNormalTimer = Timer(delay, () {
      if (!mounted) return;
      if (_animation == _PetAnimation.normal) {
        _playAnimation(_PetAnimation.normalEnd);
      } else {
        _scheduleRandomNormalEnd();
      }
    });
  }

  void _handlePetEvent(String event) {
    if (!mounted) return;
    if (event == 'panelClosed') {
      _panelProcess = null;
      return;
    }
    if (event == 'allTodosCompleted') {
      _scheduleAllTodosCompletedCelebration();
    }
    final next = switch (event) {
      'inputFocus' => _PetAnimation.busy,
      'inputEnd' => _PetAnimation.busyEnd,
      'todoDone' => _PetAnimation.todoDone,
      'allTodosCompleted' => _PetAnimation.todoDone,
      _ => null,
    };
    if (next != null && next != _animation) {
      _playAnimation(next);
    }
  }

  void _playAnimation(_PetAnimation animation) {
    if (widget.windowRole == PetWindowRole.bubble) {
      final event = switch (animation) {
        _PetAnimation.busy => 'inputFocus',
        _PetAnimation.busyEnd => 'inputEnd',
        _PetAnimation.todoDone => 'todoDone',
        _ => null,
      };
      if (event != null) {
        unawaited(_peerWindowController!.invoke('petEvent', event));
      }
      return;
    }
    _randomNormalTimer?.cancel();
    _animationCompletionTimer?.cancel();
    _busyAnimationSafetyTimer?.cancel();
    _busyAnimationSafetyTimer = null;
    setState(() {
      _animation = animation;
      _animationRevision++;
    });
    if (animation == _PetAnimation.busy) {
      _busyAnimationSafetyTimer = Timer(
        _busyAnimationSafetyLimit,
        _expireBusyAnimation,
      );
    }
    if (animation != _PetAnimation.normal &&
        animation != _PetAnimation.busy &&
        !_windowDragging) {
      final duration = _animationDurations[_animationAsset];
      if (duration != null) {
        _animationCompletionTimer = Timer(
          duration + const Duration(milliseconds: 100),
          () => _onAnimationCompleted('fallback-timer-fired'),
        );
      }
    }
  }

  void _expireBusyAnimation() {
    _busyAnimationSafetyTimer = null;
    if (!mounted || _animation != _PetAnimation.busy || _windowDragging) {
      return;
    }
    if (_bubbleInputActive || _bubbleEditInputActive) return;
    // Treat the external caret sample as stale. This also prevents
    // _onAnimationCompleted from immediately restarting d.gif.
    _caretIdleTimer?.cancel();
    _caretIdleTimer = null;
    _systemCaretActive = false;
    _caretIdleSuppressed = true;
    _playAnimation(_PetAnimation.busyEnd);
  }

  void _onPointerDown(PointerDownEvent event) {
    if (event.buttons != kPrimaryMouseButton) return;
    final resizeWithCtrl = HardwareKeyboard.instance.logicalKeysPressed.any(
      (key) =>
          key == LogicalKeyboardKey.controlLeft ||
          key == LogicalKeyboardKey.controlRight,
    );
    _pointerDownPosition = event.position;
    _pointerDragging = false;
    _longPressTriggered = false;
    _resizeCandidate = resizeWithCtrl;
    _resizing = false;
    _resizeStartScale = _petScale;
    _resizeStartCursorY = null;
    _petResizeSamplePending = false;
    _longPressTimer?.cancel();
    _longPressTimer = Timer(const Duration(milliseconds: 250), () {
      if (!mounted || _pointerDownPosition == null || _pointerDragging) return;
      if (_resizeCandidate) {
        _resizing = true;
        _longPressTriggered = true;
        return;
      }
      _longPressTriggered = true;
      _playAnimation(_PetAnimation.longPress);
    });
  }

  void _onPointerMove(PointerMoveEvent event) {
    final origin = _pointerDownPosition;
    if (origin == null) return;
    if (_resizing) {
      if (_isFlutterTest) {
        final scale =
            _resizeStartScale -
            (event.position.dy -
                    (_pointerDownPosition?.dy ?? event.position.dy)) *
                _petScalePerDragPixel;
        _setLayoutPreview(scale: scale);
        return;
      }
      unawaited(_samplePetResizeCursor());
      return;
    }
    if (_resizeCandidate || _pointerDragging) return;
    if ((event.position - origin).distance < 10) return;
    _pointerDragging = true;
    _longPressTimer?.cancel();
    _startWindowDrag();
  }

  Future<void> _startWindowDrag() async {
    _windowDragging = true;
    if (_animation != _PetAnimation.longPress) {
      _playAnimation(_PetAnimation.longPress);
    } else {
      setState(() {});
    }
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_windowDragging) return;
    try {
      await windowManager.startDragging();
      _finishWindowDrag('native-startDragging-returned');
    } on MissingPluginException {
      // Widget tests do not load the native window manager plugin.
    } catch (_) {
      // A position write failure must not block hiding or exiting the pet.
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    _longPressTimer?.cancel();
    if (_resizing) {
      _setLayoutPreview();
      _resetPointerGesture();
      return;
    }
    if (_pointerDownPosition != null &&
        !_pointerDragging &&
        !_longPressTriggered) {
      _playAnimation(_PetAnimation.tap);
      _setBubbleVisible(!_bubbleVisible);
    }
    _resetPointerGesture();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _longPressTimer?.cancel();
    if (_resizing) _setLayoutPreview();
    _resetPointerGesture();
  }

  void _resetPointerGesture() {
    _pointerDownPosition = null;
    _pointerDragging = false;
    _longPressTriggered = false;
    _resizeCandidate = false;
    _resizing = false;
    _resizeStartCursorY = null;
  }

  @override
  void onWindowMoved() {
    _finishWindowDrag('onWindowMoved');
    _positionSaveDebounce?.cancel();
    _positionSaveDebounce = Timer(
      const Duration(milliseconds: 250),
      _saveWindowPosition,
    );
  }

  Future<void> _saveWindowPosition() async {
    if (_isFlutterTest ||
        widget.windowRole != PetWindowRole.pet ||
        !_petVisible) {
      return;
    }
    try {
      final position = await windowManager.getPosition();
      await _PetWindowPositionStore.save(
        position,
        scale: _petScale,
        bubbleHeight: _bubbleHeight,
      );
    } on MissingPluginException {
      // Widget tests do not load the native window manager plugin.
    }
  }

  void _finishWindowDrag(String source) {
    if (!_windowDragging || !mounted) {
      return;
    }
    _windowDragging = false;
    _playAnimation(_PetAnimation.normal);
    _scheduleRandomNormalEnd();
  }

  void _onAnimationCompleted(String source) {
    if (!mounted) return;
    if (_animation == _PetAnimation.normal || _windowDragging) {
      return;
    }
    _animationCompletionTimer?.cancel();
    _animationCompletionTimer = null;
    if ((_systemCaretActive && !_caretIdleSuppressed) ||
        (_bubbleInputActive && !_bubbleInputCaretLost) ||
        (_bubbleEditInputActive && !_bubbleInputCaretLost)) {
      _playAnimation(_PetAnimation.busy);
      return;
    }
    _playAnimation(_PetAnimation.normal);
    _scheduleRandomNormalEnd();
  }

  Process? _panelProcess;
  bool _openingPanel = false;

  Future<bool> _showExistingPanel() async {
    if (!Platform.isWindows) return false;
    try {
      return await _systemChannel.invokeMethod<bool>(
            'showExistingControlPanel',
          ) ==
          true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _hasExistingPanel() async {
    if (!Platform.isWindows) return false;
    try {
      return await _systemChannel.invokeMethod<bool>(
            'hasExistingControlPanel',
          ) ==
          true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _waitForPanelWindow() async {
    for (var attempt = 0; attempt < 40; attempt++) {
      if (await _showExistingPanel()) {
        await Future<void>.delayed(const Duration(milliseconds: 120));
        await _showExistingPanel();
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<bool> _focusExistingPanelAfterMenuCloses() async {
    if (!await _hasExistingPanel()) return false;
    for (var attempt = 0; attempt < 6; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (await _showExistingPanel()) return true;
    }
    // The panel exists, so do not launch a second instance if Windows keeps
    // the tray menu's foreground lock for longer than the retry window.
    return true;
  }

  Future<void> _openPanelWindow() async {
    if (_openingPanel) {
      await _focusExistingPanelAfterMenuCloses();
      return;
    }
    _openingPanel = true;
    try {
      if (await _focusExistingPanelAfterMenuCloses()) return;

      final executable = File(Platform.resolvedExecutable);
      final process = await Process.start(
        executable.path,
        ['--control-panel', '--parent-pid=$pid'],
        workingDirectory: executable.parent.path,
        mode: ProcessStartMode.detached,
      );
      _panelProcess = process;
      try {
        await _systemChannel.invokeMethod<bool>(
          'assignControlPanelToJob',
          process.pid,
        );
      } catch (_) {
        // The native parent-process wait remains the lifecycle guarantee.
      }
      await _waitForPanelWindow();
    } catch (_) {
    } finally {
      _openingPanel = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.windowRole == PetWindowRole.bubble) {
      return _buildBubbleWindow();
    }
    final assetSize = _assetSize;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapDown: (_) =>
            // ignore: deprecated_member_use
            trayManager.popUpContextMenu(bringAppToFront: true),
        child: Listener(
          key: const ValueKey('pet-pointer-listener'),
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerCancel,
          child: SizedBox.expand(
            child: Stack(
              alignment: Alignment.bottomCenter,
              children: [
                Positioned(
                  key: const ValueKey('pet-animation-position'),
                  left: (_petWindowWidth - _petStageWidth) / 2,
                  bottom: 0,
                  child: SizedBox(
                    width: _petStageWidth,
                    height: _petStageHeight,
                    child: Transform.scale(
                      key: const ValueKey('pet-animation-scale'),
                      scale: _petScale,
                      alignment: Alignment.bottomCenter,
                      child: AnimatedGif(
                        asset: _animationAsset,
                        revision: _animationRevision,
                        width: assetSize.width,
                        height: assetSize.height,
                        offset: _assetOffset,
                        loop:
                            _animation == _PetAnimation.normal ||
                            _animation == _PetAnimation.busy ||
                            _windowDragging,
                        onCompleted: () =>
                            _onAnimationCompleted('player-completed'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBubbleWindow() => Scaffold(
    backgroundColor: Colors.transparent,
    body: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: 0,
          left: 0,
          child: _TodoSpeechBubble(
            height: _temporaryBubbleHeight ?? _bubbleHeight,
            todos: _todos,
            showAllTodosCompleted: _showingAllTodosCompleted,
            reminderActive: _reminderTodos.isNotEmpty,
            onReminderConfirmed: () {
              setState(() => _reminderTodos = const []);
              unawaited(_refreshTodos());
              if (widget.windowRole == PetWindowRole.bubble) {
                unawaited(_peerWindowController?.invoke('reminderConfirmed'));
              }
            },
            controller: _bubbleTodoController,
            recurrence: _bubbleTodoRecurrence,
            draftReminderActive: _bubbleTodoReminderOffsetMinutes != null,
            onDueDatePressed: _pickBubbleTodoDueDate,
            onReminderSelected: _setBubbleDraftReminder,
            onRecurrenceChanged: _setBubbleDraftRecurrence,
            focusNode: _bubbleTodoFocusNode,
            onAdd: _addBubbleTodo,
            onBlankTap: _addBubbleTodo,
            onClose: () => _setBubbleVisible(false),
            onToggle: _toggleBubbleTodo,
            onAddSubtask: _addBubbleSubtask,
            onToggleSubtask: _toggleBubbleSubtask,
            onRenameSubtask: _renameBubbleSubtask,
            onDeleteSubtask: _deleteBubbleSubtask,
            onMakeSubtask: _makeBubbleSubtask,
            onMakeSubtaskAt: _makeBubbleSubtask,
            onTodoRecurrenceChanged: _setBubbleTodoRecurrence,
            onReorder: _reorderBubbleTodo,
            onPromoteSubtask: _promoteBubbleSubtask,
            onMoveSubtask: _moveBubbleSubtask,
            onMenu: _showBubbleTodoMenu,
            onEdit: _renameBubbleTodo,
            onEditFocusChanged: _handleBubbleEditFocus,
            updateInfo: _updateInfo,
            updateStatus: _updateStatus,
            updateDownloadedBytes: _updateDownloadedBytes,
            onUpdateNow: _requestUpdateDownload,
            onUpdateDismissed: _requestUpdateDismissal,
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: _bubbleResizeHitHeight,
          child: MouseRegion(
            cursor: SystemMouseCursors.resizeUpDown,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _beginBubbleResize,
              onPointerMove: _updateBubbleResize,
              onPointerUp: (_) => _endBubbleResize(),
              onPointerCancel: (_) => _endBubbleResize(),
            ),
          ),
        ),
      ],
    ),
  );
}

// ignore: unused_element
class _LegacyTodoSpeechBubble extends StatelessWidget {
  const _LegacyTodoSpeechBubble({required this.todos});

  final List<TodoEntry> todos;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 300,
    height: 220,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xb3ffffff),
            border: Border.all(color: const Color(0xfffde8ed)),
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Color(0x29ffb6c1),
                offset: Offset(0, 4),
                blurRadius: 16,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 18,
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        '待办清单 ✨',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xff4a4a4a),
                        ),
                      ),
                    ),
                    Container(
                      width: 18,
                      height: 18,
                      decoration: const BoxDecoration(
                        color: Color(0xfffff0f3),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.close,
                        size: 9,
                        color: Color(0xffff8fa4),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 102,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  children: [
                    for (final todo in todos.take(4)) ...[
                      _LegacyTodoBubbleRow(todo: todo),
                      if (todo != todos.take(4).last)
                        const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 32,
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 32,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          color: const Color(0xfffff0f3),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Text(
                          '添加新任务...',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xff9ca3af),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: const Color(0xffffb6c1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.add,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 142,
          bottom: -10,
          child: CustomPaint(
            size: const Size(8, 10),
            painter: _BubbleTailPainter(),
          ),
        ),
      ],
    ),
  );
}

class _LegacyTodoBubbleRow extends StatelessWidget {
  const _LegacyTodoBubbleRow({required this.todo});

  final TodoEntry todo;

  @override
  Widget build(BuildContext context) {
    final completed = todo.completedAt != null;
    return SizedBox(
      height: 18,
      child: Row(
        children: [
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              color: completed ? const Color(0xffffb6c1) : Colors.white,
              border: completed
                  ? null
                  : Border.all(color: const Color(0xffffb6c1), width: 1.5),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: completed
                ? const Icon(Icons.check, size: 10, color: Colors.white)
                : null,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              todo.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: completed
                    ? const Color(0xff9ca3af)
                    : const Color(0xff4a4a4a),
                decoration: completed ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TodoSpeechBubble extends StatefulWidget {
  const _TodoSpeechBubble({
    required this.height,
    required this.todos,
    required this.showAllTodosCompleted,
    required this.draftReminderActive,
    required this.onReminderConfirmed,
    required this.controller,
    required this.focusNode,
    required this.recurrence,
    required this.reminderActive,
    required this.onDueDatePressed,
    required this.onReminderSelected,
    required this.onAdd,
    required this.onBlankTap,
    required this.onClose,
    required this.onToggle,
    required this.onAddSubtask,
    required this.onToggleSubtask,
    required this.onRenameSubtask,
    required this.onDeleteSubtask,
    required this.onMakeSubtask,
    required this.onMakeSubtaskAt,
    required this.onTodoRecurrenceChanged,
    required this.onRecurrenceChanged,
    required this.onReorder,
    required this.onPromoteSubtask,
    required this.onMoveSubtask,
    required this.onMenu,
    required this.onEdit,
    required this.onEditFocusChanged,
    required this.updateInfo,
    required this.updateStatus,
    required this.updateDownloadedBytes,
    required this.onUpdateNow,
    required this.onUpdateDismissed,
  });

  final double height;
  final List<TodoEntry> todos;
  final bool showAllTodosCompleted;
  final bool draftReminderActive;
  final VoidCallback onReminderConfirmed;
  final TextEditingController controller;
  final FocusNode focusNode;
  final TodoRecurrence recurrence;
  final bool reminderActive;
  final VoidCallback onDueDatePressed;
  final ValueChanged<String> onReminderSelected;
  final ValueChanged<TodoRecurrence> onRecurrenceChanged;
  final VoidCallback onAdd;
  final VoidCallback onBlankTap;
  final VoidCallback onClose;
  final ValueChanged<TodoEntry> onToggle;
  final Future<void> Function(TodoEntry, String) onAddSubtask;
  final Future<void> Function(TodoEntry, TodoSubtask) onToggleSubtask;
  final Future<void> Function(TodoEntry, TodoSubtask, String) onRenameSubtask;
  final Future<void> Function(TodoEntry, TodoSubtask) onDeleteSubtask;
  final Future<void> Function(TodoEntry, TodoEntry) onMakeSubtask;
  final Future<void> Function(
    TodoEntry,
    TodoEntry, {
    String? targetSubtaskId,
    bool after,
  })
  onMakeSubtaskAt;
  final Future<void> Function(TodoEntry, TodoRecurrence)
  onTodoRecurrenceChanged;
  final Future<void> Function(TodoEntry, TodoEntry, bool) onReorder;
  final Future<void> Function(TodoSubtaskDragData, TodoEntry, bool)
  onPromoteSubtask;
  final Future<void> Function(
    TodoSubtaskDragData, {
    required int targetParentId,
    String? targetSubtaskId,
    bool after,
  })
  onMoveSubtask;
  final void Function(TodoEntry, Offset, VoidCallback) onMenu;
  final Future<void> Function(TodoEntry, String) onEdit;
  final ValueChanged<bool> onEditFocusChanged;
  final _UpdateInfo? updateInfo;
  final _UpdateStatus updateStatus;
  final int updateDownloadedBytes;
  final VoidCallback onUpdateNow;
  final VoidCallback onUpdateDismissed;

  @override
  State<_TodoSpeechBubble> createState() => _TodoSpeechBubbleState();
}

class _TodoSpeechBubbleState extends State<_TodoSpeechBubble> {
  final _editController = TextEditingController();
  final _editFocusNode = FocusNode();
  final _editFieldRegionKey = GlobalKey();
  int? _editingTodoId;
  bool _editingAtPointerDown = false;
  final Set<int> _addingSubtaskTodoIds = <int>{};

  void _startAddingSubtask(TodoEntry todo) =>
      setState(() => _addingSubtaskTodoIds.add(todo.id));

  Future<void> _finishAddingSubtask(TodoEntry todo, String title) async {
    setState(() => _addingSubtaskTodoIds.remove(todo.id));
    await widget.onAddSubtask(todo, title);
  }

  _UpdateInfo? get updateInfo => widget.updateInfo;
  _UpdateStatus get updateStatus => widget.updateStatus;
  int get updateDownloadedBytes => widget.updateDownloadedBytes;
  VoidCallback get onUpdateNow => widget.onUpdateNow;
  VoidCallback get onUpdateDismissed => widget.onUpdateDismissed;

  List<TodoEntry> get todos => widget.todos;
  TextEditingController get controller => widget.controller;
  FocusNode get focusNode => widget.focusNode;
  TodoRecurrence get recurrence => widget.recurrence;
  bool get draftReminderActive => widget.draftReminderActive;
  VoidCallback get onDueDatePressed => widget.onDueDatePressed;
  ValueChanged<String> get onReminderSelected => widget.onReminderSelected;
  ValueChanged<TodoRecurrence> get onRecurrenceChanged =>
      widget.onRecurrenceChanged;
  Future<void> Function(TodoEntry, TodoRecurrence)
  get onTodoRecurrenceChanged => widget.onTodoRecurrenceChanged;
  VoidCallback get onAdd => widget.onAdd;
  VoidCallback get onBlankTap => widget.onBlankTap;
  VoidCallback get onClose => widget.onClose;
  ValueChanged<TodoEntry> get onToggle => widget.onToggle;
  Future<void> Function(
    TodoEntry,
    TodoEntry, {
    String? targetSubtaskId,
    bool after,
  })
  get onMakeSubtaskAt => widget.onMakeSubtaskAt;
  void Function(TodoEntry, Offset, VoidCallback) get onMenu => widget.onMenu;

  @override
  void initState() {
    super.initState();
    _editFocusNode.addListener(_handleEditFocus);
  }

  @override
  void didUpdateWidget(covariant _TodoSpeechBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_editingTodoId != null &&
        !widget.todos.any((todo) => todo.id == _editingTodoId)) {
      _cancelEditing();
    }
  }

  @override
  void dispose() {
    final id = _editingTodoId;
    if (id != null) {
      final title = _editController.text.trim();
      for (final todo in todos) {
        if (todo.id == id && title.isNotEmpty && title != todo.title) {
          unawaited(widget.onEdit(todo, title));
          break;
        }
      }
    }
    if (_editFocusNode.hasFocus) widget.onEditFocusChanged(false);
    _editFocusNode.removeListener(_handleEditFocus);
    _editController.dispose();
    _editFocusNode.dispose();
    super.dispose();
  }

  void _handleEditFocus() {
    widget.onEditFocusChanged(_editFocusNode.hasFocus);
  }

  Future<void> _startEditing(TodoEntry todo, {bool selectAll = false}) async {
    if (todo.completedAt != null || _editingTodoId == todo.id) return;
    if (_editingTodoId != null) await _finishEditing();
    _editController.text = todo.title;
    setState(() => _editingTodoId = todo.id);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _editingTodoId != todo.id) return;
    if (Platform.isWindows && !_isFlutterTest) {
      try {
        await windowManager.focus();
      } catch (_) {}
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _editingTodoId != todo.id) return;
    }
    _editFocusNode.requestFocus();
    _editController.selection = selectAll
        ? TextSelection(
            baseOffset: 0,
            extentOffset: _editController.text.length,
          )
        : TextSelection.collapsed(offset: _editController.text.length);
  }

  Future<void> _finishEditing() async {
    final id = _editingTodoId;
    if (id == null) return;
    TodoEntry? todo;
    for (final item in todos) {
      if (item.id == id) {
        todo = item;
        break;
      }
    }
    final title = _editController.text.trim();
    setState(() => _editingTodoId = null);
    _editFocusNode.unfocus();
    if (todo != null && title.isNotEmpty && title != todo.title) {
      await widget.onEdit(todo, title);
    }
  }

  void _cancelEditing() {
    if (_editingTodoId == null) return;
    setState(() => _editingTodoId = null);
    _editFocusNode.unfocus();
  }

  Future<void> _closeBubble() async {
    await _finishEditing();
    if (mounted) onClose();
  }

  Widget _buildBubbleTopLevelDropTarget(
    TodoEntry target, {
    required bool after,
  }) {
    return DragTarget<Object>(
      key: ValueKey(
        'bubble-top-level-drop-${target.id}-${after ? 'after' : 'before'}',
      ),
      onWillAcceptWithDetails: (details) =>
          details.data is TodoSubtaskDragData ||
          (details.data is TodoEntry &&
              (details.data as TodoEntry).id != target.id),
      onAcceptWithDetails: (details) {
        if (details.data is TodoSubtaskDragData) {
          widget.onPromoteSubtask(
            details.data as TodoSubtaskDragData,
            target,
            after,
          );
        } else {
          widget.onReorder(details.data as TodoEntry, target, after);
        }
      },
      builder: (context, candidates, rejected) => SizedBox(
        height: candidates.isEmpty ? 10 : 34,
        width: double.infinity,
        child: candidates.isEmpty
            ? null
            : DecoratedBox(
                decoration: const BoxDecoration(color: Color(0x44ffb6c1)),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final updateBeforeReminder =
        updateStatus == _UpdateStatus.downloading && widget.reminderActive;
    return TextSelectionTheme(
      data: TextSelectionTheme.of(
        context,
      ).copyWith(selectionColor: _bubbleSelectionColor),
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _editingAtPointerDown = _editingTodoId != null,
        onPointerUp: (event) {
          if (_editingTodoId != null && _editingAtPointerDown) {
            final renderObject = _editFieldRegionKey.currentContext
                ?.findRenderObject();
            if (renderObject is RenderBox && renderObject.hasSize) {
              final origin = renderObject.localToGlobal(Offset.zero);
              final bounds = Rect.fromLTWH(
                origin.dx,
                origin.dy,
                renderObject.size.width,
                renderObject.size.height,
              );
              if (!bounds.contains(event.position)) {
                unawaited(_finishEditing());
              }
            }
            return;
          }
          final p = event.localPosition;
          if (p.dy <= 24) return;
          final inHeaderClose = p.dx >= 250 && p.dy <= 42;
          final inTodoArea = p.dy >= 48 && p.dy < widget.height - 52;
          final inInputArea = p.dy >= widget.height - 52;
          if (!inHeaderClose && !inTodoArea && !inInputArea) {
            focusNode.unfocus();
          }
        },
        child: SizedBox(
          width: 300,
          height: widget.height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xe6ffffff),
                  border: Border.all(color: const Color(0xfffde8ed)),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x29ffb6c1),
                      offset: Offset(0, 4),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (updateBeforeReminder)
                      _UpdateNotice(
                        key: const ValueKey('bubble-update-notice'),
                        info: updateInfo,
                        status: updateStatus,
                        downloadedBytes: updateDownloadedBytes,
                        onUpdateNow: onUpdateNow,
                        onDismissed: onUpdateDismissed,
                      ),
                    if (updateBeforeReminder) const SizedBox(height: 8),
                    if (widget.reminderActive)
                      const Text(
                        key: ValueKey('bubble-reminder-title'),
                        '🔔 今天还有任务没完成哦！',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xffff69b4),
                        ),
                      )
                    else
                      SizedBox(
                        height: 18,
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '今日待办✨️',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xff4a4a4a),
                                ),
                              ),
                            ),
                            Listener(
                              onPointerUp: (_) => unawaited(_closeBubble()),
                              child: _BubbleButtonTooltip(
                                title: '关闭气泡',
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: const BoxDecoration(
                                    color: Color(0xfffff0f3),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: const Icon(
                                    Icons.close,
                                    size: 9,
                                    color: Color(0xffff8fa4),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    SizedBox(height: widget.reminderActive ? 14 : 5),
                    if (!updateBeforeReminder &&
                        updateStatus != _UpdateStatus.idle)
                      _UpdateNotice(
                        key: const ValueKey('bubble-update-notice'),
                        info: updateInfo,
                        status: updateStatus,
                        downloadedBytes: updateDownloadedBytes,
                        onUpdateNow: onUpdateNow,
                        onDismissed: onUpdateDismissed,
                      ),
                    if (!updateBeforeReminder &&
                        updateStatus != _UpdateStatus.idle)
                      const SizedBox(height: 12),
                    Expanded(
                      child: ScrollConfiguration(
                        behavior: ScrollConfiguration.of(
                          context,
                        ).copyWith(scrollbars: false),
                        child: widget.reminderActive
                            ? ListView.builder(
                                itemCount: todos.length,
                                itemBuilder: (context, index) => _TodoBubbleRow(
                                  todo: todos[index],
                                  editing: false,
                                  editController: _editController,
                                  editFocusNode: _editFocusNode,
                                  editFieldRegionKey: _editFieldRegionKey,
                                  onEditTap: () {},
                                  onEditSubmitted: () {},
                                  onBlankTap: onBlankTap,
                                  onToggle: () => onToggle(todos[index]),
                                  addingSubtask: false,
                                  onAddSubtask: () {},
                                  onSubmitSubtask: (_) async {},
                                  onToggleSubtask: (_) async {},
                                  onRenameSubtask: (_, _) async {},
                                  onDeleteSubtask: (_) async {},
                                  onMakeSubtask: (_) async {},
                                  onMakeSubtaskAt:
                                      (
                                        _, {
                                        String? targetSubtaskId,
                                        bool after = false,
                                      }) async {},
                                  onRecurrenceChanged: (_) {},
                                  onMenu: (_) {},
                                  onPromoteSubtask: widget.onPromoteSubtask,
                                  onMoveSubtask: widget.onMoveSubtask,
                                ),
                              )
                            : widget.showAllTodosCompleted
                            ? const _BubbleEmptyPlaceholder(
                                title: '今天所有任务都完成啦~',
                                subtitle: '辛苦了，休息一下吧 🌸',
                                titleBold: true,
                              )
                            : todos.isEmpty
                            ? const _BubbleEmptyPlaceholder()
                            : GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: onBlankTap,
                                child: ListView(
                                  physics: const _BubbleScrollPhysics(),
                                  padding: EdgeInsets.zero,
                                  children: [
                                    for (
                                      var index = 0;
                                      index < todos.length;
                                      index++
                                    ) ...[
                                      _buildBubbleTopLevelDropTarget(
                                        todos[index],
                                        after: false,
                                      ),
                                      _TodoBubbleRow(
                                        todo: todos[index],
                                        editing:
                                            _editingTodoId == todos[index].id,
                                        editController: _editController,
                                        editFocusNode: _editFocusNode,
                                        editFieldRegionKey: _editFieldRegionKey,
                                        onEditTap: () => _startEditing(
                                          todos[index],
                                          selectAll: true,
                                        ),
                                        onEditSubmitted: _finishEditing,
                                        onBlankTap: onBlankTap,
                                        onToggle: () => onToggle(todos[index]),
                                        addingSubtask: _addingSubtaskTodoIds
                                            .contains(todos[index].id),
                                        onAddSubtask: () =>
                                            _startAddingSubtask(todos[index]),
                                        onSubmitSubtask: (title) =>
                                            _finishAddingSubtask(
                                              todos[index],
                                              title,
                                            ),
                                        onToggleSubtask: (subtask) =>
                                            widget.onToggleSubtask(
                                              todos[index],
                                              subtask,
                                            ),
                                        onRenameSubtask: (subtask, title) =>
                                            widget.onRenameSubtask(
                                              todos[index],
                                              subtask,
                                              title,
                                            ),
                                        onDeleteSubtask: (subtask) =>
                                            widget.onDeleteSubtask(
                                              todos[index],
                                              subtask,
                                            ),
                                        onMakeSubtask: (dragged) =>
                                            widget.onMakeSubtask(
                                              dragged,
                                              todos[index],
                                            ),
                                        onMakeSubtaskAt:
                                            (
                                              dragged, {
                                              String? targetSubtaskId,
                                              bool after = false,
                                            }) => onMakeSubtaskAt(
                                              dragged,
                                              todos[index],
                                              targetSubtaskId: targetSubtaskId,
                                              after: after,
                                            ),
                                        onRecurrenceChanged: (value) =>
                                            onTodoRecurrenceChanged(
                                              todos[index],
                                              value,
                                            ),
                                        onMenu: (position) => onMenu(
                                          todos[index],
                                          position,
                                          () => unawaited(
                                            _startEditing(
                                              todos[index],
                                              selectAll: true,
                                            ),
                                          ),
                                        ),
                                        onPromoteSubtask:
                                            (drag, target, after) =>
                                                widget.onPromoteSubtask(
                                                  drag,
                                                  target,
                                                  after,
                                                ),
                                        onMoveSubtask: widget.onMoveSubtask,
                                      ),
                                    ],
                                    _buildBubbleTopLevelDropTarget(
                                      todos.last,
                                      after: true,
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (widget.reminderActive)
                      SizedBox(
                        key: const ValueKey('bubble-reminder-confirm-button'),
                        width: double.infinity,
                        height: 32,
                        child: FilledButton(
                          onPressed: widget.onReminderConfirmed,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xffffb6c1),
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: const Color(0xffffdce2),
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(6),
                              ),
                            ),
                          ),
                          child: const Text('确认'),
                        ),
                      )
                    else
                      SizedBox(
                        height: 32,
                        child: Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 32,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                alignment: Alignment.centerLeft,
                                decoration: BoxDecoration(
                                  color: const Color(0xfffff0f3),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: TextFieldTapRegion(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: TextField(
                                          controller: controller,
                                          focusNode: focusNode,
                                          onSubmitted: (_) => onAdd(),
                                          textInputAction: TextInputAction.done,
                                          cursorWidth: _bubbleCursorWidth,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: Color(0xff4a4a4a),
                                          ),
                                          decoration: const InputDecoration(
                                            border: InputBorder.none,
                                            isDense: true,
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                        ),
                                      ),
                                      if (controller.text.isNotEmpty) ...[
                                        _RecurrenceInputButton(
                                          key: const ValueKey(
                                            'bubble-recurrence-button',
                                          ),
                                          visible: true,
                                          value: recurrence,
                                          onChanged: onRecurrenceChanged,
                                          bubbleStyle: true,
                                        ),
                                        _BubbleInputIconButton(
                                          key: const ValueKey(
                                            'bubble-due-date-button',
                                          ),
                                          tooltip: '截止日期',
                                          icon: LucideIcons.calendarDays300,
                                          active: true,
                                          onPressed: onDueDatePressed,
                                        ),
                                        _BubbleReminderButton(
                                          key: const ValueKey(
                                            'bubble-reminder-button',
                                          ),
                                          active: draftReminderActive,
                                          onSelected: onReminderSelected,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Listener(
                              onPointerUp: (_) => onAdd(),
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: const Color(0xffffb6c1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.add,
                                  size: 15,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              Positioned(
                left: 142,
                bottom: -10,
                child: CustomPaint(
                  size: const Size(8, 10),
                  painter: _BubbleTailPainter(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BubbleHoverSurface extends StatelessWidget {
  const _BubbleHoverSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SizedBox.square(dimension: 22, child: child);
}

class _BubbleInputIconButton extends StatelessWidget {
  const _BubbleInputIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.active = false,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) => Tooltip(
    richMessage: TextSpan(
      style: const TextStyle(
        color: Color(0xff4a4a4a),
        fontSize: 12,
        height: 1.0,
      ),
      children: [
        TextSpan(
          text: tooltip,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        const TextSpan(text: '\n\n设置任务截止日期'),
      ],
    ),
    preferBelow: false,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xfffde8ed), width: 1),
      borderRadius: BorderRadius.circular(6),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    child: _BubbleHoverSurface(
      child: IconButton(
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 22, height: 22),
        splashRadius: 12,
        style: const ButtonStyle(
          overlayColor: WidgetStatePropertyAll(Colors.transparent),
          backgroundColor: WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(Colors.transparent),
        ),
        icon: Icon(icon, size: 17, color: const Color(0xffffb6c1)),
      ),
    ),
  );
}

class _BubbleReminderButton extends StatelessWidget {
  const _BubbleReminderButton({
    required this.active,
    required this.onSelected,
    super.key,
  });

  final bool active;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => Tooltip(
    richMessage: const TextSpan(
      style: TextStyle(color: Color(0xff4a4a4a), fontSize: 12, height: 1.0),
      children: [
        TextSpan(
          text: '提醒',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        TextSpan(text: '\n\n设置任务提醒时间'),
      ],
    ),
    preferBelow: false,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xfffde8ed), width: 1),
      borderRadius: BorderRadius.circular(6),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    child: _BubbleHoverSurface(
      child: Theme(
        data: Theme.of(context).copyWith(
          popupMenuTheme: const PopupMenuThemeData(
            textStyle: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: Color(0xff4a4a4a),
            ),
          ),
        ),
        child: PopupMenuButton<String>(
          onSelected: onSelected,
          padding: EdgeInsets.zero,
          splashRadius: 12,
          tooltip: '',
          style: const ButtonStyle(
            overlayColor: WidgetStatePropertyAll(Colors.transparent),
            backgroundColor: WidgetStatePropertyAll(Colors.transparent),
            shadowColor: WidgetStatePropertyAll(Colors.transparent),
          ),
          icon: Icon(
            active ? LucideIcons.bellRing300 : LucideIcons.bell300,
            size: 17,
            color: const Color(0xffffb6c1),
          ),
          color: const Color(0xfffffbfc),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: const BorderSide(color: Color(0xfffde8ed)),
          ),
          constraints: const BoxConstraints(minWidth: 150),
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'later',
              height: 34,
              child: Text(
                '今天晚些时候（${_bubbleLaterReminderLabel(DateTime.now())}）',
              ),
            ),
            const PopupMenuItem(
              value: 'tomorrow',
              height: 34,
              child: Text('明天 9:00'),
            ),
            const PopupMenuItem(
              value: 'nextWeek',
              height: 34,
              child: Text('下周 9:00'),
            ),
            const PopupMenuItem(
              value: 'custom',
              height: 34,
              child: Text('自定义日期和时间'),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<DateTime?> showBubbleDateTimePicker({
  required BuildContext context,
  required DateTime initialDateTime,
  required DateTime firstDate,
  required DateTime lastDate,
  bool showTime = true,
}) => showDialog<DateTime>(
  context: context,
  barrierDismissible: true,
  barrierColor: Colors.transparent,
  builder: (_) => _BubbleDateTimePicker(
    initialDateTime: initialDateTime,
    firstDate: firstDate,
    lastDate: lastDate,
    showTime: showTime,
  ),
);

class _BubbleDateTimePicker extends StatefulWidget {
  const _BubbleDateTimePicker({
    required this.initialDateTime,
    required this.firstDate,
    required this.lastDate,
    required this.showTime,
  });

  final DateTime initialDateTime;
  final DateTime firstDate;
  final DateTime lastDate;
  final bool showTime;

  @override
  State<_BubbleDateTimePicker> createState() => _BubbleDateTimePickerState();
}

class _BubbleDateTimePickerState extends State<_BubbleDateTimePicker> {
  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  late int _hour;
  late int _minute;
  late TextEditingController _dateController;
  late TextEditingController _timeController;

  @override
  void initState() {
    super.initState();
    _selectedDate = _dateOnly(widget.initialDateTime);
    _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);
    _hour = widget.showTime ? widget.initialDateTime.hour : 23;
    _minute = widget.showTime ? widget.initialDateTime.minute : 59;
    _dateController = TextEditingController(text: _formatDate(_selectedDate));
    _timeController = TextEditingController(text: _formatTime(_hour, _minute));
  }

  @override
  void dispose() {
    _dateController.dispose();
    _timeController.dispose();
    super.dispose();
  }

  DateTime get _firstDate => _dateOnly(widget.firstDate);
  DateTime get _lastDate => _dateOnly(widget.lastDate);

  DateTime? get _inputDate => _parseDate(_dateController.text);
  ({int hour, int minute})? get _inputTime => _parseTime(_timeController.text);

  bool get _canConfirm {
    final date = _inputDate;
    return date != null &&
        !date.isBefore(_firstDate) &&
        !date.isAfter(_lastDate) &&
        (!widget.showTime || _inputTime != null);
  }

  void _selectDate(DateTime date) {
    if (date.isBefore(_firstDate) || date.isAfter(_lastDate)) return;
    setState(() {
      _selectedDate = _dateOnly(date);
      _visibleMonth = DateTime(date.year, date.month);
      _dateController.text = _formatDate(_selectedDate);
    });
  }

  void _changeMonth(int offset) {
    final next = DateTime(_visibleMonth.year, _visibleMonth.month + offset);
    if (next.isBefore(DateTime(_firstDate.year, _firstDate.month)) ||
        next.isAfter(DateTime(_lastDate.year, _lastDate.month))) {
      return;
    }
    setState(() => _visibleMonth = next);
  }

  void _onDateChanged(String _) {
    final date = _inputDate;
    if (date != null &&
        !date.isBefore(_firstDate) &&
        !date.isAfter(_lastDate)) {
      _selectedDate = date;
      _visibleMonth = DateTime(date.year, date.month);
    }
    setState(() {});
  }

  void _onTimeChanged(String _) {
    final time = _inputTime;
    if (time != null) {
      _hour = time.hour;
      _minute = time.minute;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => TextSelectionTheme(
    data: TextSelectionTheme.of(
      context,
    ).copyWith(selectionColor: _bubbleSelectionColor),
    child: Dialog(
      insetPadding: EdgeInsets.zero,
      backgroundColor: Colors.transparent,
      elevation: 0,
      child: Transform.translate(
        offset: const Offset(0, -_petBubbleTailHeight / 2),
        child: Container(
          key: const ValueKey('bubble-date-time-picker'),
          width: 300,
          constraints: BoxConstraints(
            minHeight: widget.showTime
                ? _bubbleDatePickerMinHeight
                : _bubbleDatePickerDateOnlyMinHeight,
          ),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xfffde8ed)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildHeader(),
                const SizedBox(height: 12),
                _buildWeekdayHeader(),
                const SizedBox(height: 12),
                _buildCalendarGrid(),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0xfffde8ed)),
                const SizedBox(height: 12),
                _buildInputRow(
                  '日期',
                  _dateController,
                  _onDateChanged,
                  'YYYY-MM-DD',
                ),
                if (widget.showTime) ...[
                  const SizedBox(height: 8),
                  _buildInputRow(
                    '时间',
                    _timeController,
                    _onTimeChanged,
                    'HH:MM',
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 36,
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const ValueKey('bubble-date-time-cancel-button'),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: const Color(0xffff8fa4),
                            side: const BorderSide(color: Color(0xffff8fa4)),
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(6),
                              ),
                            ),
                          ),
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text(
                            '取消',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          key: const ValueKey(
                            'bubble-date-time-confirm-button',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xffffb6c1),
                            disabledBackgroundColor: const Color(0xffffdce2),
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(6),
                              ),
                            ),
                          ),
                          onPressed: _canConfirm
                              ? () {
                                  final date = _inputDate!;
                                  final time = widget.showTime
                                      ? _inputTime!
                                      : (hour: 23, minute: 59);
                                  Navigator.of(context).pop(
                                    DateTime(
                                      date.year,
                                      date.month,
                                      date.day,
                                      time.hour,
                                      time.minute,
                                    ),
                                  );
                                }
                              : null,
                          child: const Text(
                            '确定',
                            style: TextStyle(fontSize: 12),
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
    ),
  );

  Widget _buildHeader() => SizedBox(
    height: 32,
    child: Row(
      children: [
        SizedBox(
          width: 40,
          child: Tooltip(
            message: '上个月',
            child: IconButton(
              onPressed: () => _changeMonth(-1),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                hoverColor: Colors.transparent,
                highlightColor: Colors.transparent,
                shadowColor: Colors.transparent,
                elevation: 0,
              ),
              icon: const Text(
                '◀',
                style: TextStyle(fontSize: 12, color: Color(0xffffb6c1)),
              ),
            ),
          ),
        ),
        Expanded(
          child: Center(
            child: Text(
              '${_visibleMonth.year}年${_visibleMonth.month}月',
              style: const TextStyle(fontSize: 12, color: Color(0xff4a4a4a)),
            ),
          ),
        ),
        SizedBox(
          width: 40,
          child: Tooltip(
            message: '下个月',
            child: IconButton(
              onPressed: () => _changeMonth(1),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                hoverColor: Colors.transparent,
                highlightColor: Colors.transparent,
                shadowColor: Colors.transparent,
                elevation: 0,
              ),
              icon: const Text(
                '▶',
                style: TextStyle(fontSize: 12, color: Color(0xffffb6c1)),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildWeekdayHeader() => SizedBox(
    height: 20,
    child: Row(
      children: [
        for (final label in ['日', '一', '二', '三', '四', '五', '六'])
          Expanded(
            child: Center(
              child: Text(
                label,
                style: TextStyle(fontSize: 12, color: Color(0xff9ca3af)),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _buildCalendarGrid() {
    final firstOfMonth = DateTime(_visibleMonth.year, _visibleMonth.month);
    final start = firstOfMonth.subtract(
      Duration(days: firstOfMonth.weekday % 7),
    );
    return Column(
      children: List.generate(6, (week) {
        return Padding(
          padding: EdgeInsets.only(bottom: week == 5 ? 0 : 4),
          child: SizedBox(
            height: 32,
            child: Row(
              children: List.generate(7, (weekday) {
                final date = start.add(Duration(days: week * 7 + weekday));
                final inMonth = date.month == _visibleMonth.month;
                final available =
                    !date.isBefore(_firstDate) && !date.isAfter(_lastDate);
                final selected = _sameDate(date, _selectedDate);
                return Expanded(
                  child: Center(
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: TextButton(
                        key: ValueKey('bubble-date-cell-${_formatDate(date)}'),
                        onPressed: available ? () => _selectDate(date) : null,
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(32, 32),
                          backgroundColor: selected
                              ? const Color(0xffffb6c1)
                              : Colors.transparent,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          '${date.day}',
                          style: TextStyle(
                            fontSize: 12,
                            color: selected
                                ? Colors.white
                                : !available || !inMonth
                                ? const Color(0xffb2b8c2)
                                : const Color(0xff4a4a4a),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        );
      }),
    );
  }

  Widget _buildInputRow(
    String label,
    TextEditingController controller,
    ValueChanged<String> onChanged,
    String hint,
  ) => SizedBox(
    height: 28,
    child: Row(
      children: [
        SizedBox(
          width: 68,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: Color(0xff4a4a4a)),
          ),
        ),
        Expanded(
          child: TextField(
            controller: controller,
            onChanged: onChanged,
            cursorWidth: _bubbleCursorWidth,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9:-]')),
            ],
            style: const TextStyle(fontSize: 12, color: Color(0xff4a4a4a)),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: const TextStyle(
                fontSize: 12,
                color: Color(0xff9ca3af),
              ),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 7,
              ),
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(4)),
                borderSide: BorderSide(color: Color(0xfffde8ed)),
              ),
              enabledBorder: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(4)),
                borderSide: BorderSide(color: Color(0xfffde8ed)),
              ),
              focusedBorder: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(4)),
                borderSide: BorderSide(color: Color(0xffffb6c1)),
              ),
            ),
          ),
        ),
      ],
    ),
  );

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static bool _sameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _formatDate(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  static String _formatTime(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  static DateTime? _parseDate(String value) {
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) return null;
    final date = DateTime(
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    );
    return _formatDate(date) == value ? date : null;
  }

  static ({int hour, int minute})? _parseTime(String value) {
    final match = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(value);
    if (match == null) return null;
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    return hour < 24 && minute < 60 ? (hour: hour, minute: minute) : null;
  }
}

class _BubbleButtonTooltip extends StatelessWidget {
  const _BubbleButtonTooltip({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    richMessage: TextSpan(
      style: const TextStyle(
        color: Color(0xff4a4a4a),
        fontSize: 12,
        height: 1.0,
      ),
      children: [
        TextSpan(
          text: title,
          style: const TextStyle(fontWeight: FontWeight.normal),
        ),
      ],
    ),
    preferBelow: false,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: const Color(0xfffde8ed), width: 1),
      borderRadius: BorderRadius.circular(6),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    child: child,
  );
}

class _UpdateNotice extends StatelessWidget {
  const _UpdateNotice({
    super.key,
    required this.info,
    required this.status,
    required this.downloadedBytes,
    required this.onUpdateNow,
    required this.onDismissed,
  });

  final _UpdateInfo? info;
  final _UpdateStatus status;
  final int downloadedBytes;
  final VoidCallback onUpdateNow;
  final VoidCallback onDismissed;

  @override
  Widget build(BuildContext context) {
    final downloading = status == _UpdateStatus.downloading;
    final failed = status == _UpdateStatus.failed;
    final update = info!;
    final version = update.version;
    final sizeBytes = update.sizeBytes;
    final progress = (downloadedBytes / sizeBytes).clamp(0.0, 1.0);
    final title = downloading
        ? '正在更新至 v$version'
        : failed
        ? '更新下载失败'
        : '发现新版本 v$version';
    final subtitle = downloading
        ? '下载进度：${_formatDownloadSize(downloadedBytes)}/${_formatDownloadSize(sizeBytes)} ${(progress * 100).toStringAsFixed(1)}%'
        : failed
        ? '请检查网络后重试'
        : '是否立即更新？';
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xfffff0f3),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xffffd5dc)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: _appFontFamily,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xff4a4a4a),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: const TextStyle(
              fontFamily: _appFontFamily,
              fontSize: 11,
              color: Color(0xff8a6870),
            ),
          ),
          if (downloading) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: const Color(0xffffdce2),
                color: const Color(0xffff8fa4),
              ),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: const ValueKey('update-dismiss-button'),
                    onPressed: onDismissed,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xffff8fa4),
                      side: const BorderSide(color: Color(0xffff8fa4)),
                      minimumSize: const Size.fromHeight(36),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(6)),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: _appFontFamily,
                        fontSize: 12,
                      ),
                    ),
                    child: const Text('暂不下载'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('update-confirm-button'),
                    onPressed: onUpdateNow,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xffffb6c1),
                      disabledBackgroundColor: const Color(0xffffdce2),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(36),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(6)),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: _appFontFamily,
                        fontSize: 12,
                      ),
                    ),
                    child: Text(failed ? '重试' : '立即更新'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String _formatDownloadSize(int bytes) =>
    '${(bytes / 1000000).toStringAsFixed(1)} MB';

List<InlineSpan> _bubbleTodoStatusSpans(TodoEntry todo) {
  final statusLines = <InlineSpan>[];
  if (todo.recurrence != TodoRecurrence.none) {
    statusLines.add(
      TextSpan(text: '循环：${todoRecurrenceLabel(todo.recurrence)}'),
    );
  }
  if (todo.dueAt != null) {
    statusLines.add(TextSpan(text: '截止：${_bubbleTodoDateTime(todo.dueAt!)}'));
  }
  if (todo.reminderEnabled) {
    final reminderAt = todo.reminderAt ?? reminderTimeFor(todo);
    statusLines.add(TextSpan(text: '提醒：${_bubbleTodoDateTime(reminderAt)}'));
  }
  return statusLines;
}

Widget _bubbleTodoStatusTooltip(TodoEntry todo, Widget child) {
  final statusLines = _bubbleTodoStatusSpans(todo);
  if (statusLines.isEmpty) return child;
  return _BubbleTodoStatusTooltip(statusLines: statusLines, child: child);
}

class _BubbleTodoStatusTooltip extends StatefulWidget {
  const _BubbleTodoStatusTooltip({
    required this.statusLines,
    required this.child,
  });

  final List<InlineSpan> statusLines;
  final Widget child;

  @override
  State<_BubbleTodoStatusTooltip> createState() =>
      _BubbleTodoStatusTooltipState();
}

class _BubbleTodoStatusTooltipState extends State<_BubbleTodoStatusTooltip> {
  Offset? _pointerPosition;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onHover: (event) => setState(() => _pointerPosition = event.position),
    child: Tooltip(
      richMessage: TextSpan(
        style: const TextStyle(
          color: Color(0xff4a4a4a),
          fontSize: 12,
          height: 20 / 12,
        ),
        children: [
          for (var index = 0; index < widget.statusLines.length; index++) ...[
            if (index > 0) const TextSpan(text: '\n'),
            widget.statusLines[index],
          ],
        ],
      ),
      waitDuration: const Duration(milliseconds: 1500),
      positionDelegate: _pointerPosition == null
          ? null
          : (position) {
              final pointer = _pointerPosition!;
              final tooltipSize = position.tooltipSize;
              final overlaySize = position.overlaySize;
              const gap = 20.0;
              final centeredLeft = pointer.dx - tooltipSize.width / 2;
              final left = centeredLeft < 0
                  ? pointer.dx + gap
                  : centeredLeft + tooltipSize.width > overlaySize.width
                  ? pointer.dx - tooltipSize.width - gap
                  : centeredLeft;
              final above = pointer.dy - tooltipSize.height - gap;
              final top = above < 0 ? pointer.dy + gap : above;
              return Offset(
                left
                    .clamp(0.0, overlaySize.width - tooltipSize.width)
                    .toDouble(),
                top
                    .clamp(0.0, overlaySize.height - tooltipSize.height)
                    .toDouble(),
              );
            },
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xfffde8ed), width: 1),
        borderRadius: BorderRadius.circular(6),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: widget.child,
    ),
  );
}

String _bubbleTodoDateTime(DateTime value) =>
    '${_formatTodoDate(value)} ${_bubbleTodoTime(value)}';

String _bubbleLaterReminderLabel(DateTime now) {
  final value = now.add(const Duration(hours: 3));
  return '${value.hour}:${value.minute.toString().padLeft(2, '0')}';
}

String _bubbleTodoTime(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

class _TodoBubbleRow extends StatelessWidget {
  const _TodoBubbleRow({
    required this.todo,
    required this.editing,
    required this.editController,
    required this.editFocusNode,
    required this.editFieldRegionKey,
    required this.onEditTap,
    required this.onEditSubmitted,
    required this.onBlankTap,
    required this.onToggle,
    required this.addingSubtask,
    required this.onAddSubtask,
    required this.onSubmitSubtask,
    required this.onToggleSubtask,
    required this.onRenameSubtask,
    required this.onDeleteSubtask,
    required this.onMakeSubtask,
    required this.onMakeSubtaskAt,
    required this.onRecurrenceChanged,
    required this.onMenu,
    required this.onPromoteSubtask,
    required this.onMoveSubtask,
  });

  final TodoEntry todo;
  final bool editing;
  final TextEditingController editController;
  final FocusNode editFocusNode;
  final GlobalKey editFieldRegionKey;
  final VoidCallback onEditTap;
  final VoidCallback onEditSubmitted;
  final VoidCallback onBlankTap;
  final VoidCallback onToggle;
  final bool addingSubtask;
  final VoidCallback onAddSubtask;
  final Future<void> Function(String) onSubmitSubtask;
  final Future<void> Function(TodoSubtask) onToggleSubtask;
  final Future<void> Function(TodoSubtask, String) onRenameSubtask;
  final Future<void> Function(TodoSubtask) onDeleteSubtask;
  final Future<void> Function(TodoEntry) onMakeSubtask;
  final Future<void> Function(TodoEntry, {String? targetSubtaskId, bool after})
  onMakeSubtaskAt;
  final ValueChanged<TodoRecurrence> onRecurrenceChanged;
  final ValueChanged<Offset> onMenu;
  final Future<void> Function(TodoSubtaskDragData, TodoEntry, bool)
  onPromoteSubtask;
  final Future<void> Function(
    TodoSubtaskDragData, {
    required int targetParentId,
    String? targetSubtaskId,
    bool after,
  })
  onMoveSubtask;

  @override
  Widget build(BuildContext context) {
    final targetKey = GlobalKey();
    return Column(
      children: [
        _buildTodoDragTarget(context, targetKey),
        if (todo.subtasks.isNotEmpty) _buildSubtaskRows(),
        if (addingSubtask)
          _BubbleNewSubtaskEditor(onSubmitted: onSubmitSubtask),
      ],
    );
  }

  Widget _buildTodoDragTarget(BuildContext context, Key targetKey) {
    final target = DragTarget<Object>(
      onWillAcceptWithDetails: (details) =>
          !editing &&
          todo.completedAt == null &&
          ((details.data is TodoEntry &&
                  (details.data as TodoEntry).id != todo.id) ||
              details.data is TodoSubtaskDragData),
      onAcceptWithDetails: (details) => details.data is TodoSubtaskDragData
          ? onMoveSubtask(
              details.data as TodoSubtaskDragData,
              targetParentId: todo.id,
            )
          : onMakeSubtask(details.data as TodoEntry),
      builder: (context, candidates, rejected) => Stack(
        clipBehavior: Clip.none,
        key: targetKey,
        children: [
          _buildRow(context, includeSubtasks: false, titleDraggable: !editing),
          if (candidates.isNotEmpty)
            const Positioned(
              top: -4,
              bottom: -4,
              left: 0,
              right: 0,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color(0x44ffb6c1),
                  border: Border.fromBorderSide(
                    BorderSide(color: Color(0xffff8fa4), width: 1),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    return target;
  }

  Widget _buildRow(
    BuildContext context, {
    bool includeSubtasks = true,
    bool titleDraggable = false,
  }) {
    final completed = todo.completedAt != null;
    return Listener(
      onPointerDown: (_) {},
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 18),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final textStyle = TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: completed
                  ? const Color(0xff9ca3af)
                  : const Color(0xff4a4a4a),
              decoration: completed ? TextDecoration.lineThrough : null,
            );
            final row = Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onToggle,
                  child: Container(
                    width: 17,
                    height: 17,
                    decoration: BoxDecoration(
                      color: completed ? const Color(0xffffb6c1) : Colors.white,
                      border: completed
                          ? null
                          : Border.all(
                              color: const Color(0xffffb6c1),
                              width: 1.5,
                            ),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: completed
                        ? const Icon(Icons.check, size: 10, color: Colors.white)
                        : null,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      editing
                          ? TextFieldTapRegion(
                              key: editFieldRegionKey,
                              child: TextField(
                                key: ValueKey('bubble-edit-todo-${todo.id}'),
                                controller: editController,
                                focusNode: editFocusNode,
                                autofocus: true,
                                onTap: editFocusNode.requestFocus,
                                onSubmitted: (_) => onEditSubmitted(),
                                keyboardType: TextInputType.text,
                                textInputAction: TextInputAction.done,
                                cursorWidth: _bubbleCursorWidth,
                                minLines: 1,
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xff4a4a4a),
                                ),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            )
                          : _buildTodoTitle(textStyle, titleDraggable),
                      if (includeSubtasks && todo.subtasks.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Column(
                            children: todo.subtasks
                                .asMap()
                                .entries
                                .map(
                                  (entry) => _BubbleSubtaskRow(
                                    key: ValueKey(
                                      'bubble-subtask-${todo.id}-${entry.value.id}-${entry.key}',
                                    ),
                                    subtask: entry.value,
                                    parentTodo: todo,
                                    parentId: todo.id,
                                    parentCompleted: completed,
                                    onToggle: () =>
                                        onToggleSubtask(entry.value),
                                    onRename: (value) =>
                                        onRenameSubtask(entry.value, value),
                                    onDelete: () =>
                                        onDeleteSubtask(entry.value),
                                    onPromote: () => onPromoteSubtask(
                                      TodoSubtaskDragData(
                                        parentId: todo.id,
                                        subtaskId: entry.value.id,
                                      ),
                                      todo,
                                      false,
                                    ),
                                    onMove: (drag, targetSubtaskId, after) =>
                                        onMoveSubtask(
                                          drag,
                                          targetParentId: todo.id,
                                          targetSubtaskId: targetSubtaskId,
                                          after: after,
                                        ),
                                  ),
                                )
                                .toList(),
                          ),
                        ),
                      if (includeSubtasks && addingSubtask)
                        _BubbleNewSubtaskEditor(
                          key: ValueKey('bubble-new-subtask-${todo.id}'),
                          onSubmitted: onSubmitSubtask,
                        ),
                    ],
                  ),
                ),
                if (!completed) const SizedBox(width: 8),
                if (!completed)
                  SizedBox.square(
                    dimension: 18,
                    child: _BubbleButtonTooltip(
                      title: '添加子项',
                      child: IconButton(
                        key: ValueKey('bubble-add-subtask-${todo.id}'),
                        padding: EdgeInsets.zero,
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xfffff0f3),
                          overlayColor: const Color(0xffffe1e7),
                          shape: const CircleBorder(),
                        ),
                        onPressed: onAddSubtask,
                        icon: const Icon(
                          Icons.add,
                          size: 14,
                          color: Color(0xffff8fa4),
                        ),
                      ),
                    ),
                  ),
              ],
            );
            return _bubbleTodoStatusTooltip(todo, row);
          },
        ),
      ),
    );
  }

  Widget _buildTodoTitle(TextStyle textStyle, bool draggable) {
    final titleContent = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: onEditTap,
      onSecondaryTapDown: (details) => onMenu(details.globalPosition),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [Text(todo.title, softWrap: true, style: textStyle)],
      ),
    );
    if (!draggable) return titleContent;
    return LongPressDraggable<TodoEntry>(
      data: todo,
      delay: const Duration(milliseconds: 180),
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          width: 260,
          height: 24,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          color: const Color(0xe6ffffff),
          alignment: Alignment.centerLeft,
          child: Text(todo.title, overflow: TextOverflow.ellipsis),
        ),
      ),
      child: titleContent,
    );
  }

  Widget _buildSubtaskRows() => Padding(
    padding: EdgeInsets.only(
      top: 2,
      left: 7,
      right: todo.completedAt == null ? 26 : 0,
    ),
    child: Column(
      children: todo.subtasks
          .asMap()
          .entries
          .expand(
            (entry) => [
              if (entry.key == 0)
                DragTarget<Object>(
                  onWillAcceptWithDetails: (details) =>
                      details.data is TodoSubtaskDragData ||
                      (details.data is TodoEntry &&
                          (details.data as TodoEntry).id != todo.id),
                  onAcceptWithDetails: (details) {
                    if (details.data is TodoSubtaskDragData) {
                      unawaited(
                        onMoveSubtask(
                          details.data as TodoSubtaskDragData,
                          targetParentId: todo.id,
                          targetSubtaskId: entry.value.id,
                        ),
                      );
                    } else {
                      unawaited(
                        onMakeSubtaskAt(
                          details.data as TodoEntry,
                          targetSubtaskId: entry.value.id,
                          after: false,
                        ),
                      );
                    }
                  },
                  builder: (context, candidates, rejected) => SizedBox(
                    height: 8,
                    width: double.infinity,
                    child: candidates.isEmpty
                        ? null
                        : const ColoredBox(color: Color(0x44ffb6c1)),
                  ),
                ),
              if (entry.key > 0)
                DragTarget<Object>(
                  onWillAcceptWithDetails: (details) =>
                      details.data is TodoSubtaskDragData ||
                      (details.data is TodoEntry &&
                          (details.data as TodoEntry).id != todo.id),
                  onAcceptWithDetails: (details) {
                    if (details.data is TodoSubtaskDragData) {
                      unawaited(
                        onMoveSubtask(
                          details.data as TodoSubtaskDragData,
                          targetParentId: todo.id,
                          targetSubtaskId: todo.subtasks[entry.key - 1].id,
                          after: true,
                        ),
                      );
                    } else {
                      unawaited(
                        onMakeSubtaskAt(
                          details.data as TodoEntry,
                          targetSubtaskId: todo.subtasks[entry.key - 1].id,
                          after: true,
                        ),
                      );
                    }
                  },
                  builder: (context, candidates, rejected) => SizedBox(
                    height: 8,
                    width: double.infinity,
                    child: candidates.isEmpty
                        ? null
                        : const ColoredBox(color: Color(0x44ffb6c1)),
                  ),
                ),
              _BubbleSubtaskRow(
                key: ValueKey(
                  'bubble-subtask-${todo.id}-${entry.value.id}-${entry.key}',
                ),
                subtask: entry.value,
                parentTodo: todo,
                parentId: todo.id,
                parentCompleted: todo.completedAt != null,
                onToggle: () => onToggleSubtask(entry.value),
                onRename: (value) => onRenameSubtask(entry.value, value),
                onDelete: () => onDeleteSubtask(entry.value),
                onPromote: () => onPromoteSubtask(
                  TodoSubtaskDragData(
                    parentId: todo.id,
                    subtaskId: entry.value.id,
                  ),
                  todo,
                  false,
                ),
                onMove: (drag, targetSubtaskId, after) => onMoveSubtask(
                  drag,
                  targetParentId: todo.id,
                  targetSubtaskId: targetSubtaskId,
                  after: after,
                ),
              ),
              if (entry.key == todo.subtasks.length - 1)
                DragTarget<Object>(
                  onWillAcceptWithDetails: (details) =>
                      details.data is TodoSubtaskDragData ||
                      (details.data is TodoEntry &&
                          (details.data as TodoEntry).id != todo.id),
                  onAcceptWithDetails: (details) {
                    if (details.data is TodoSubtaskDragData) {
                      unawaited(
                        onMoveSubtask(
                          details.data as TodoSubtaskDragData,
                          targetParentId: todo.id,
                          targetSubtaskId: entry.value.id,
                          after: true,
                        ),
                      );
                    } else {
                      unawaited(
                        onMakeSubtaskAt(
                          details.data as TodoEntry,
                          targetSubtaskId: entry.value.id,
                          after: true,
                        ),
                      );
                    }
                  },
                  builder: (context, candidates, rejected) => SizedBox(
                    height: 8,
                    width: double.infinity,
                    child: candidates.isEmpty
                        ? null
                        : const ColoredBox(color: Color(0x44ffb6c1)),
                  ),
                ),
            ],
          )
          .toList(),
    ),
  );
}

class _BubbleSubtaskRow extends StatefulWidget {
  const _BubbleSubtaskRow({
    super.key,
    required this.subtask,
    required this.parentTodo,
    required this.parentId,
    required this.parentCompleted,
    required this.onToggle,
    required this.onRename,
    required this.onDelete,
    required this.onPromote,
    required this.onMove,
  });

  final TodoSubtask subtask;
  final TodoEntry parentTodo;
  final int parentId;
  final bool parentCompleted;
  final VoidCallback onToggle;
  final ValueChanged<String> onRename;
  final Future<void> Function() onDelete;
  final VoidCallback onPromote;
  final Future<void> Function(TodoSubtaskDragData, String?, bool) onMove;

  @override
  State<_BubbleSubtaskRow> createState() => _BubbleSubtaskRowState();
}

class _BubbleSubtaskRowState extends State<_BubbleSubtaskRow> {
  bool _editing = false;
  final _focusNode = FocusNode();

  void _startEditing() {
    if (_editing || widget.parentCompleted) return;
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_editing) return;
      _focusNode.requestFocus();
      _controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _controller.text.length,
      );
    });
  }

  Future<void> _finishEditing() async {
    if (!_editing) return;
    final value = _controller.text.trim();
    setState(() => _editing = false);
    _focusNode.unfocus();
    if (value.isNotEmpty && value != widget.subtask.title) {
      widget.onRename(value);
    }
  }

  Future<void> _showSubtaskMenu(Offset position) async {
    final selected = await showMenu<String>(
      context: context,
      color: Colors.white,
      elevation: 0,
      shape: _menuShape,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: const [
        PopupMenuItem<String>(
          value: 'edit',
          height: 25,
          child: Text('编辑', style: _menuTextStyle),
        ),
        PopupMenuItem<String>(
          value: 'delete',
          height: 25,
          child: Text('删除', style: _menuTextStyle),
        ),
      ],
    );
    if (selected == 'edit' && mounted) _startEditing();
    if (selected == 'delete' && mounted) await widget.onDelete();
  }

  late final TextEditingController _controller = TextEditingController(
    text: widget.subtask.title,
  );

  @override
  void didUpdateWidget(covariant _BubbleSubtaskRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.subtask.id != widget.subtask.id) {
      _controller.value = TextEditingValue(
        text: widget.subtask.title,
        selection: TextSelection.collapsed(offset: widget.subtask.title.length),
      );
      _editing = false;
    } else if (!_controller.selection.isValid &&
        _controller.text != widget.subtask.title) {
      _controller.text = widget.subtask.title;
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drag = TodoSubtaskDragData(
      parentId: widget.parentId,
      subtaskId: widget.subtask.id,
    );
    final row = LongPressDraggable<TodoSubtaskDragData>(
      data: drag,
      maxSimultaneousDrags: _editing ? 0 : 1,
      delay: const Duration(milliseconds: 180),
      hapticFeedbackOnStart: false,
      feedback: Material(
        color: Colors.transparent,
        child: Text(widget.subtask.title),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: widget.parentCompleted ? null : widget.onToggle,
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: widget.subtask.isCompleted
                      ? const Color(0xffffb6c1)
                      : Colors.white,
                  border: widget.subtask.isCompleted
                      ? null
                      : Border.all(color: const Color(0xffffb6c1), width: 1.5),
                  shape: BoxShape.circle,
                ),
                child: widget.subtask.isCompleted
                    ? const Icon(Icons.check, size: 8, color: Colors.white)
                    : null,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: _bubbleTodoStatusTooltip(
                widget.parentTodo,
                widget.parentCompleted
                    ? Text(
                        widget.subtask.title,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xff9ca3af),
                          decoration: TextDecoration.lineThrough,
                        ),
                      )
                    : _editing
                    ? TextField(
                        controller: _controller,
                        focusNode: _focusNode,
                        autofocus: true,
                        cursorWidth: _bubbleCursorWidth,
                        enableInteractiveSelection: true,
                        onSubmitted: (_) => unawaited(_finishEditing()),
                        onTapOutside: (_) => unawaited(_finishEditing()),
                        style: TextStyle(
                          fontSize: 12,
                          color: widget.subtask.isCompleted
                              ? const Color(0xff9ca3af)
                              : const Color(0xff4a4a4a),
                          decoration: widget.subtask.isCompleted
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                        decoration: const InputDecoration(
                          isDense: true,
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      )
                    : GestureDetector(
                        onDoubleTap: _startEditing,
                        onSecondaryTapDown: (details) =>
                            _showSubtaskMenu(details.globalPosition),
                        child: Text(
                          widget.subtask.title,
                          style: TextStyle(
                            fontSize: 12,
                            color: widget.subtask.isCompleted
                                ? const Color(0xff9ca3af)
                                : const Color(0xff4a4a4a),
                            decoration: widget.subtask.isCompleted
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
    return DragTarget<TodoSubtaskDragData>(
      onWillAcceptWithDetails: (details) =>
          details.data.subtaskId != widget.subtask.id,
      onAcceptWithDetails: (details) {
        final box = context.findRenderObject() as RenderBox?;
        final local = box?.globalToLocal(details.offset);
        final after = local == null || local.dy >= (box!.size.height / 2);
        unawaited(widget.onMove(details.data, widget.subtask.id, after));
      },
      builder: (context, candidates, rejected) => AnimatedContainer(
        duration: const Duration(milliseconds: 100),
        color: candidates.isEmpty
            ? Colors.transparent
            : const Color(0x44ffb6c1),
        child: row,
      ),
    );
  }
}

class _BubbleNewSubtaskEditor extends StatefulWidget {
  const _BubbleNewSubtaskEditor({super.key, required this.onSubmitted});

  final Future<void> Function(String) onSubmitted;

  @override
  State<_BubbleNewSubtaskEditor> createState() =>
      _BubbleNewSubtaskEditorState();
}

class _BubbleNewSubtaskEditorState extends State<_BubbleNewSubtaskEditor> {
  final _controller = TextEditingController();
  String _value = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 3, left: 7, right: 26),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: const Color(0xffffb6c1), width: 1.5),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: TextField(
            key: const ValueKey('bubble-new-subtask-input'),
            autofocus: true,
            controller: _controller,
            cursorWidth: _bubbleCursorWidth,
            onChanged: (value) => _value = value,
            onSubmitted: widget.onSubmitted,
            onTapOutside: (_) => widget.onSubmitted(_value),
            textInputAction: TextInputAction.done,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Color(0xff4a4a4a),
            ),
            decoration: const InputDecoration(
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
      ],
    ),
  );
}

class _BubbleEmptyPlaceholder extends StatelessWidget {
  const _BubbleEmptyPlaceholder({
    this.title = '今天没有待办哦~',
    this.subtitle = '可以休息一下啦 🌸',
    this.titleBold = false,
  });

  final String title;
  final String subtitle;
  final bool titleBold;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.auto_awesome, size: 20, color: Color(0xffffb6c1)),
        const SizedBox(height: 12),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            fontWeight: titleBold ? FontWeight.w700 : FontWeight.w500,
            color: Color(0xffff69b4),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: Color(0xff9ca3af)),
        ),
      ],
    ),
  );
}

class _BubbleTailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xe6ffffff));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class AnimatedGif extends StatefulWidget {
  const AnimatedGif({
    required this.asset,
    required this.revision,
    required this.width,
    required this.height,
    required this.offset,
    required this.loop,
    required this.onCompleted,
    super.key,
  });

  final String asset;
  final int revision;
  final double width;
  final double height;
  final Offset offset;
  final bool loop;
  final VoidCallback onCompleted;

  @override
  State<AnimatedGif> createState() => _AnimatedGifState();
}

class _AnimatedGifState extends State<AnimatedGif> {
  ui.Codec? _codec;
  ui.Image? _image;
  Timer? _timer;
  int _frame = 0;
  int _frameCount = 0;
  int _generation = 0;
  late Size _displaySize;
  late Offset _displayOffset;

  @override
  void initState() {
    super.initState();
    _displaySize = Size(widget.width, widget.height);
    _displayOffset = widget.offset;
    _load();
  }

  @override
  void didUpdateWidget(covariant AnimatedGif oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.asset != widget.asset ||
        oldWidget.revision != widget.revision) {
      _generation++;
      _timer?.cancel();
      _codec?.dispose();
      _codec = null;
      _frame = 0;
      _load();
    }
  }

  Future<void> _load() async {
    final generation = _generation;
    final data = await rootBundle.load(widget.asset);
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(data));
    if (!mounted || generation != _generation) {
      codec.dispose();
      return;
    }
    _codec = codec;
    _frameCount = codec.frameCount;
    await _showNextFrame(generation);
  }

  Future<void> _showNextFrame(int generation) async {
    final codec = _codec;
    if (codec == null || !mounted || generation != _generation) return;
    if (!widget.loop && _frame >= _frameCount) {
      widget.onCompleted();
      return;
    }
    final frame = await codec.getNextFrame();
    if (!mounted || generation != _generation) {
      frame.image.dispose();
      return;
    }
    final oldImage = _image;
    setState(() {
      _image = frame.image;
      if (_frame == 0) {
        _displaySize = Size(widget.width, widget.height);
        _displayOffset = widget.offset;
      }
    });
    if (oldImage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => oldImage.dispose());
    }
    _frame++;
    _timer = Timer(frame.duration, () => _showNextFrame(generation));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _image?.dispose();
    _codec?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: Stack(
      children: [
        if (_image != null)
          Positioned(
            left: (_petStageWidth - _displaySize.width) / 2 + _displayOffset.dx,
            top: _petStageHeight - _displaySize.height + _displayOffset.dy,
            width: _displaySize.width,
            height: _displaySize.height,
            child: RawImage(
              image: _image,
              width: _displaySize.width,
              height: _displaySize.height,
              fit: BoxFit.none,
              filterQuality: FilterQuality.medium,
            ),
          ),
      ],
    ),
  );
}
