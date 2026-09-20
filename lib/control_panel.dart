part of 'main.dart';

const _controlPanelFontFamily = 'Microsoft YaHei';

ThemeData _controlPanelTheme() {
  const accent = Color(0xff0078d4);
  const foreground = Color(0xff111827);
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: _controlPanelFontFamily,
    scaffoldBackgroundColor: Colors.white,
    colorScheme: const ColorScheme.light(
      primary: accent,
      onPrimary: Colors.white,
      surface: Colors.white,
      onSurface: foreground,
      outline: Color(0xffe5e7eb),
    ),
  );
  return base.copyWith(
    iconTheme: const IconThemeData(size: 18, color: Color(0xff626b77)),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(32, 32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 40),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        foregroundColor: const Color(0xff374151),
        side: const BorderSide(color: Color(0xffdfe3e8)),
        textStyle: const TextStyle(
          fontFamily: _controlPanelFontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 40),
        textStyle: const TextStyle(
          fontFamily: _controlPanelFontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    splashFactory: NoSplash.splashFactory,
    hoverColor: const Color(0xfff3f4f6),
    focusColor: const Color(0xffeff6ff),
    dialogTheme: const DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(side: BorderSide(color: Color(0xffe5e7eb))),
    ),
    tooltipTheme: TooltipThemeData(
      preferBelow: false,
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      textStyle: TextStyle(
        fontFamily: _controlPanelFontFamily,
        color: const Color(0xff4a4a4a),
        fontSize: 12,
        height: 1,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.all(Radius.circular(3)),
        boxShadow: [
          BoxShadow(
            color: Color(0x26000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
    ),
    textTheme: base.textTheme.apply(
      bodyColor: foreground,
      displayColor: foreground,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(8)),
        borderSide: BorderSide(color: Color(0xffe5e7eb)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(8)),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      shape: const CircleBorder(),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.hovered)) {
          return const BorderSide(color: Color(0xff111111), width: 1);
        }
        if (states.contains(WidgetState.selected)) {
          return const BorderSide(color: Color(0xff0078d4), width: 1.5);
        }
        return const BorderSide(color: Color(0xffd1d5db), width: 1);
      }),
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? const Color(0xff0078d4)
            : Colors.transparent,
      ),
    ),
    switchTheme: const SwitchThemeData(
      overlayColor: WidgetStatePropertyAll(Colors.transparent),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.all(const Color(0xffcbd5e1)),
      thickness: WidgetStateProperty.all(5),
      radius: const Radius.circular(3),
      crossAxisMargin: 0,
    ),
  );
}

class ControlPanelApp extends StatelessWidget {
  const ControlPanelApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Remielle 控制面板',
    theme: _controlPanelTheme(),
    home: const ControlPanelPage(),
  );
}

enum _PanelSection { today, earlier, planned, completed, settings, help }

class ControlPanelPage extends StatefulWidget {
  const ControlPanelPage({super.key});

  @override
  State<ControlPanelPage> createState() => _ControlPanelPageState();
}

class _ControlPanelPageState extends State<ControlPanelPage>
    with WindowListener {
  final _todoController = TextEditingController();
  final _todoFocusNode = FocusNode();
  final _editController = TextEditingController();
  final _editFocusNode = FocusNode();
  final _todoScrollController = ScrollController();
  final _todos = <TodoEntry>[];
  _PanelData? _persistedData;
  _PanelSection _section = _PanelSection.today;
  int _nextTodoId = 1;
  bool _launchAtStartup = false;
  bool _exitTrayOnPetExit = true;
  bool _skipTodoDeleteConfirmation = false;
  bool _bubbleVisibleByDefault = true;
  bool _autoUpdate = false;
  TodoRecurrence _newTodoRecurrence = TodoRecurrence.none;
  int? _newTodoReminderOffsetMinutes;
  DateTime? _newTodoReminderAt;
  DateTime? _newTodoDueAt;
  bool _checkingForUpdate = false;
  bool _updatingStartup = false;
  bool _closing = false;
  bool _inputSessionActive = false;
  Offset _lastPointerPosition = const Offset(24, 24);
  int? _hoveredTodoId;
  int? _editingTodoId;
  int? _editingSubtaskParentId;
  String? _editingSubtaskId;
  int? _addingSubtaskTodoId;
  int? _selectedTodoId;
  String _pendingSubtaskTitle = '';
  final Set<int> _expandedSubtaskTodoIds = <int>{};
  final Set<DateTime> _expandedArchiveDays = <DateTime>{};
  final Set<DateTime> _expandedPlannedDays = <DateTime>{};
  StreamSubscription<FileSystemEvent>? _todoFileWatcher;
  Timer? _todoRefreshDebounce;
  Timer? _midnightArchiveRefreshTimer;
  bool _todoRefreshPending = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    _todoFocusNode.addListener(_onInputFocusChanged);
    _todoController.addListener(_onTodoInputChanged);
    _editFocusNode.addListener(_onInputFocusChanged);
    _initializePanel();
    _initializeTodoWatcher();
    _scheduleMidnightArchiveRefresh();
  }

  Future<void> _initializePanel() async {
    if (!_isFlutterTest) await windowManager.setPreventClose(true);
    final data = await _PanelDataStore.load();
    if (!mounted) return;
    setState(() {
      _persistedData = data;
      _todos
        ..clear()
        ..addAll(data.todos);
      _nextTodoId =
          _todos.fold<int>(
            0,
            (maxId, todo) => todo.id > maxId ? todo.id : maxId,
          ) +
          1;
      _launchAtStartup = data.launchAtStartup;
      _exitTrayOnPetExit = data.exitTrayOnPetExit;
      _skipTodoDeleteConfirmation = data.skipTodoDeleteConfirmation;
      _bubbleVisibleByDefault = data.bubbleVisibleByDefault;
      _autoUpdate = data.autoUpdate;
    });
  }

  @override
  void dispose() {
    _todoFileWatcher?.cancel();
    _todoRefreshDebounce?.cancel();
    _midnightArchiveRefreshTimer?.cancel();
    windowManager.removeListener(this);
    _todoFocusNode.removeListener(_onInputFocusChanged);
    _todoController.removeListener(_onTodoInputChanged);
    _editFocusNode.removeListener(_onInputFocusChanged);
    _todoFocusNode.dispose();
    _editFocusNode.dispose();
    _todoController.dispose();
    _editController.dispose();
    _todoScrollController.dispose();
    super.dispose();
  }

  Future<void> _initializeTodoWatcher() async {
    if (_isFlutterTest) return;
    final file = _PanelDataStore._file;
    await file.parent.create(recursive: true);
    _todoFileWatcher = file.parent.watch().listen((event) {
      if (!event.path.toLowerCase().endsWith('control_panel.json')) return;
      _todoRefreshDebounce?.cancel();
      _todoRefreshDebounce = Timer(
        const Duration(milliseconds: 120),
        _refreshTodosFromDisk,
      );
    });
  }

  Future<void> _refreshTodosFromDisk() async {
    final data = await _PanelDataStore.load();
    if (!mounted) return;
    if (_editingTodoId != null || _editingSubtaskId != null) {
      _todoRefreshPending = true;
      return;
    }
    setState(() {
      _persistedData = data;
      _todos
        ..clear()
        ..addAll(data.todos);
      _nextTodoId =
          _todos.fold<int>(
            0,
            (maxId, todo) => todo.id > maxId ? todo.id : maxId,
          ) +
          1;
    });
  }

  void _scheduleMidnightArchiveRefresh() {
    _midnightArchiveRefreshTimer?.cancel();
    _midnightArchiveRefreshTimer = Timer(
      _timeUntilNextMidnight(DateTime.now()),
      () {
        unawaited(_refreshTodosFromDisk());
        _scheduleMidnightArchiveRefresh();
      },
    );
  }

  void _onInputFocusChanged() {
    if ((_todoFocusNode.hasFocus || _editFocusNode.hasFocus) &&
        !_inputSessionActive) {
      _inputSessionActive = true;
      _sendPetEvent('inputFocus');
    }
  }

  void _onTodoInputChanged() {
    if (mounted) setState(() {});
  }

  void _endInputSession() {
    if (!_inputSessionActive) return;
    _inputSessionActive = false;
    _sendPetEvent('inputEnd');
  }

  Future<void> _addTodo() async {
    final value = _todoController.text.trim();
    _endInputSession();
    FocusManager.instance.primaryFocus?.unfocus();
    if (value.isEmpty) return;
    final now = DateTime.now();
    final recurrence = _newTodoRecurrence;
    final dueAt = _newTodoDueAt;
    final reminderOffsetMinutes = _newTodoReminderOffsetMinutes;
    final reminderAt = _newTodoReminderAt;
    late TodoEntry created;
    final committed = await _PanelDataStore.update((latest) {
      final nextId =
          latest.todos.fold<int>(
            0,
            (maxId, todo) => todo.id > maxId ? todo.id : maxId,
          ) +
          1;
      created = TodoEntry(
        id: nextId,
        title: value,
        createdAt: now,
        dueAt: dueAt,
        dueAtSource: TodoDueAtSource.user,
        recurrence: recurrence,
        reminderEnabled: reminderOffsetMinutes != null,
        reminderOffsetMinutes: reminderOffsetMinutes,
        reminderAt: reminderAt,
        recurrenceSeriesId: recurrence == TodoRecurrence.none
            ? null
            : nextId.toString(),
      );
      return latest.copyWith(todos: [...latest.todos, created]);
    });
    if (!mounted) return;
    final remainsVisible = switch (_section) {
      _PanelSection.today => todayPanelTodos([created], now).isNotEmpty,
      _PanelSection.earlier => earlierTodos([created], now).isNotEmpty,
      _PanelSection.planned => plannedTodos([created], now).isNotEmpty,
      _PanelSection.completed ||
      _PanelSection.settings ||
      _PanelSection.help => false,
    };
    setState(() {
      _persistedData = committed;
      _todos
        ..clear()
        ..addAll(committed.todos);
      _selectedTodoId = created.id;
      if (!remainsVisible) {
        _section = earlierTodos([created], now).isNotEmpty
            ? _PanelSection.earlier
            : _PanelSection.today;
      }
      _todoController.clear();
      _newTodoRecurrence = TodoRecurrence.none;
      _newTodoReminderOffsetMinutes = null;
      _newTodoReminderAt = null;
      _newTodoDueAt = null;
    });
  }

  Future<void> _pickNewTodoDueDate() async {
    final picked = await showPanelDateTimePicker(
      context: context,
      initialDateTime: _newTodoDueAt ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      showTime: false,
      anchor: _lastPointerPosition,
    );
    if (picked == null || !mounted) return;
    setState(
      () => _newTodoDueAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        picked.hour,
        picked.minute,
        59,
      ),
    );
  }

  Future<void> _setReminderPreset({
    TodoEntry? todo,
    required String value,
  }) async {
    final now = DateTime.now();
    DateTime? at;
    if (value == 'later') {
      at = DateTime(now.year, now.month, now.day, now.hour + 3);
    }
    if (value == 'tomorrow') {
      final d = now.add(const Duration(days: 1));
      at = DateTime(d.year, d.month, d.day, 9);
    }
    if (value == 'nextWeek') {
      final d = now.add(Duration(days: 8 - now.weekday));
      at = DateTime(d.year, d.month, d.day, 9);
    }
    if (value == 'custom') {
      final picked = await showPanelDateTimePicker(
        context: context,
        initialDateTime: now,
        firstDate: now,
        lastDate: DateTime(2100),
        showTime: true,
        anchor: _lastPointerPosition,
      );
      if (picked == null || !mounted) return;
      at = picked;
    }
    if (at == null) return;
    if (todo == null) {
      setState(() {
        _newTodoReminderAt = at;
        _newTodoReminderOffsetMinutes = 0;
      });
    } else {
      final index = _todos.indexWhere((item) => item.id == todo.id);
      if (index < 0) return;
      setState(
        () => _todos[index] = _todos[index].copyWith(
          reminderEnabled: true,
          reminderOffsetMinutes: 0,
          reminderAt: at,
          clearRemindedAt: true,
        ),
      );
      await _savePanelData();
    }
  }

  String _laterReminderLabel() {
    final now = DateTime.now();
    final hour = now.hour + 3;
    return '${(hour % 24).toString().padLeft(2, '0')}:00';
  }

  Future<void> _completeTodo(TodoEntry todo) async {
    if (_editingTodoId == todo.id) _cancelEditing();
    final index = _todos.indexWhere((item) => item.id == todo.id);
    if (index < 0) return;
    final completedAt = DateTime.now();
    setState(() => completeTodoAndGenerateNext(_todos, todo.id, completedAt));
    await _savePanelData();
    await _sendPetEvent(
      _todayTodosAreCompleted(_todos) ? 'allTodosCompleted' : 'todoDone',
    );
  }

  Future<void> _restoreTodo(TodoEntry todo) async {
    final index = _todos.indexWhere((item) => item.id == todo.id);
    if (index < 0) return;
    setState(() => restoreTodoAndRemoveGeneratedNext(_todos, todo.id));
    await _savePanelData();
  }

  Future<void> _moveTodoToToday(TodoEntry todo) async {
    final index = _todos.indexWhere((item) => item.id == todo.id);
    if (index < 0 || todo.completedAt != null) return;
    final today = DateTime.now();
    setState(() {
      _todos[index] = todo.copyWith(
        dueAt: DateTime(today.year, today.month, today.day, 23, 59, 59),
        dueAtSource: TodoDueAtSource.user,
      );
      _section = _PanelSection.today;
    });
    await _savePanelData();
  }

  Future<void> _dropTodo(
    TodoEntry dragged,
    DateTime day,
    bool completed, {
    TodoEntry? before,
    TodoEntry? after,
    bool preserveDueAt = false,
  }) async {
    if (!_todos.any((todo) => todo.id == dragged.id)) return;
    final targetDay = _startOfDay(day);
    final targetItems =
        (preserveDueAt ? todayPanelTodos(_todos, targetDay) : _todos)
            .where(
              (todo) =>
                  (todo.completedAt != null) == completed &&
                  (preserveDueAt ||
                      _isSameDay(todo.dueAt ?? todo.createdAt, targetDay)) &&
                  todo.id != dragged.id,
            )
            .toList()
          ..sort((a, b) => todoSortAt(a).compareTo(todoSortAt(b)));
    var insertIndex = targetItems.length;
    if (before != null) {
      final index = targetItems.indexWhere((todo) => todo.id == before.id);
      if (index >= 0) {
        insertIndex = index;
      }
    } else if (after != null) {
      final index = targetItems.indexWhere((todo) => todo.id == after.id);
      if (index >= 0) insertIndex = index + 1;
    }
    final reordered = List<TodoEntry>.of(targetItems)
      ..insert(
        insertIndex,
        dragged.copyWith(
          dueAt: preserveDueAt ? dragged.dueAt : targetDay,
          dueAtSource: preserveDueAt
              ? dragged.dueAtSource
              : TodoDueAtSource.user,
          clearRemindedAt: true,
          completedAt: completed
              ? (dragged.completedAt ?? DateTime.now())
              : null,
          clearCompletedAt: !completed,
        ),
      );
    final updates = <int, TodoEntry>{};
    for (var i = 0; i < reordered.length; i++) {
      updates[reordered[i].id] = reordered[i].copyWith(
        sortOrder: targetDay.add(Duration(hours: 12, minutes: i)),
      );
    }
    setState(() {
      for (var i = 0; i < _todos.length; i++) {
        _todos[i] = updates[_todos[i].id] ?? _todos[i];
      }
    });
    await _savePanelData();
  }

  Future<void> _requestDeleteTodo(TodoEntry todo) async {
    if (!_skipTodoDeleteConfirmation) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => _DeleteTodoDialog(
          title: todo.title,
          confirmKey: const ValueKey('confirm-delete-todo'),
          accentColor: const Color(0xff0078d4),
          onCancelled: () => Navigator.of(context).pop(false),
          onConfirmed: () => Navigator.of(context).pop(true),
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    if (_editingTodoId == todo.id) _cancelEditing();
    final deletingIncomplete = todo.completedAt == null;
    setState(() => _todos.removeWhere((item) => item.id == todo.id));
    await _savePanelData();
    if (deletingIncomplete && _allTodosAreCompleted(_todos)) {
      await _sendPetEvent('allTodosCompleted');
    }
  }

  Future<void> _startEditing(TodoEntry todo) async {
    if (_editingTodoId == todo.id) return;
    if (_editingTodoId != null) _finishEditing();
    if (_editingSubtaskId != null) await _finishEditingSubtask();
    _editController.text = todo.title;
    setState(() => _editingTodoId = todo.id);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || _editingTodoId != todo.id) return;
    _editFocusNode.requestFocus();
    _editController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _editController.text.length,
    );
  }

  void _finishEditing() {
    final editingId = _editingTodoId;
    if (editingId == null) return;
    final value = _editController.text.trim();
    final index = _todos.indexWhere((todo) => todo.id == editingId);
    setState(() {
      if (index >= 0 && value.isNotEmpty) {
        _todos[index] = _todos[index].copyWith(
          title: value,
          nextTodoUserModified: _todos[index].generatedFromTodoId != null,
        );
      }
      _editingTodoId = null;
    });
    _editFocusNode.unfocus();
    _endInputSession();
    _savePanelData();
  }

  void _cancelEditing() {
    if (_editingTodoId == null) return;
    setState(() => _editingTodoId = null);
    _editFocusNode.unfocus();
    _endInputSession();
    if (_todoRefreshPending) {
      _todoRefreshPending = false;
      unawaited(_refreshTodosFromDisk());
    }
  }

  Future<void> _startEditingSubtask(TodoEntry todo, TodoSubtask subtask) async {
    if (_editingTodoId != null) _finishEditing();
    if (_editingSubtaskParentId == todo.id && _editingSubtaskId == subtask.id) {
      return;
    }
    if (_editingSubtaskId != null) await _finishEditingSubtask();
    _editController.text = subtask.title;
    setState(() {
      _editingSubtaskParentId = todo.id;
      _editingSubtaskId = subtask.id;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted ||
        _editingSubtaskParentId != todo.id ||
        _editingSubtaskId != subtask.id) {
      return;
    }
    _editFocusNode.requestFocus();
    _editController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _editController.text.length,
    );
  }

  Future<void> _finishEditingSubtask() async {
    final parentId = _editingSubtaskParentId;
    final subtaskId = _editingSubtaskId;
    if (parentId == null || subtaskId == null) return;
    final value = _editController.text.trim();
    final index = _todos.indexWhere((todo) => todo.id == parentId);
    setState(() {
      if (index >= 0 && value.isNotEmpty) {
        final todo = _todos[index];
        _todos[index] = todo.copyWith(
          subtasks: todo.subtasks
              .map(
                (item) =>
                    item.id == subtaskId ? item.copyWith(title: value) : item,
              )
              .toList(),
        );
      }
      _editingSubtaskParentId = null;
      _editingSubtaskId = null;
    });
    _editFocusNode.unfocus();
    _endInputSession();
    await _savePanelData();
  }

  Future<void> _deleteSubtask(TodoEntry todo, TodoSubtask subtask) async {
    final index = _todos.indexWhere((item) => item.id == todo.id);
    if (index < 0) return;
    if (_editingSubtaskParentId == todo.id && _editingSubtaskId == subtask.id) {
      setState(() {
        _editingSubtaskParentId = null;
        _editingSubtaskId = null;
      });
      _editFocusNode.unfocus();
    }
    setState(
      () => _todos[index] = todo.copyWith(
        subtasks: todo.subtasks.where((item) => item.id != subtask.id).toList(),
      ),
    );
    await _savePanelData();
  }

  Future<void> _showSubtaskMenu(
    TodoEntry todo,
    TodoSubtask subtask,
    Offset globalPosition,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final position = overlay.globalToLocal(globalPosition);
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromSize(
        Rect.fromLTWH(position.dx, position.dy, 0, 0),
        overlay.size,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(3)),
      ),
      items: const [
        PopupMenuItem(value: 'edit', height: 36, child: Text('编辑')),
        PopupMenuItem(value: 'delete', height: 36, child: Text('删除')),
      ],
    );
    if (!mounted) return;
    if (selected == 'edit') {
      await _startEditingSubtask(todo, subtask);
    } else if (selected == 'delete') {
      await _deleteSubtask(todo, subtask);
    }
  }

  Future<void> _setTodoRecurrence(
    TodoEntry todo,
    TodoRecurrence recurrence,
  ) async {
    final index = _todos.indexWhere((item) => item.id == todo.id);
    if (index < 0) return;
    setState(() {
      final current = _todos[index];
      _todos[index] = recurrence == TodoRecurrence.none
          ? current.copyWith(
              recurrence: recurrence,
              clearDueAt: current.dueAtSource == TodoDueAtSource.recurrence,
              dueAtSource: TodoDueAtSource.user,
            )
          : current.copyWith(
              recurrence: recurrence,
              dueAt:
                  current.dueAt ??
                  _defaultTodoDueDate(DateTime.now(), recurrence),
              dueAtSource: current.dueAt == null
                  ? TodoDueAtSource.recurrence
                  : current.dueAtSource,
            );
    });
    await _savePanelData();
  }

  void _addSubtask(TodoEntry todo) => setState(() {
    _addingSubtaskTodoId = todo.id;
    _pendingSubtaskTitle = '';
    _expandedSubtaskTodoIds.add(todo.id);
  });

  Future<void> _createSubtask(TodoEntry todo, String title) async {
    final value = title.trim();
    if (mounted) setState(() => _addingSubtaskTodoId = null);
    if (value.isEmpty) return;
    final index = _todos.indexWhere((item) => item.id == todo.id);
    if (index < 0 || todo.completedAt != null) return;
    setState(
      () => _todos[index] = todo.copyWith(
        subtasks: [
          ...todo.subtasks,
          TodoSubtask.create().copyWith(title: value),
        ],
      ),
    );
    await _savePanelData();
  }

  Future<void> _toggleSubtask(TodoEntry todo, TodoSubtask subtask) async {
    final index = _todos.indexWhere((item) => item.id == todo.id);
    if (index < 0 || todo.completedAt != null) return;
    setState(() {
      _todos[index] = todo.copyWith(
        subtasks: todo.subtasks
            .map(
              (item) => item.id == subtask.id
                  ? item.copyWith(isCompleted: !item.isCompleted)
                  : item,
            )
            .toList(),
      );
    });
    await _savePanelData();
  }

  Future<void> _makeSubtask(TodoEntry dragged, TodoEntry target) async {
    if (dragged.id == target.id || target.completedAt != null) return;
    final draggedIndex = _todos.indexWhere((item) => item.id == dragged.id);
    final targetIndex = _todos.indexWhere((item) => item.id == target.id);
    if (draggedIndex < 0 || targetIndex < 0) return;
    final moved = [TodoSubtask.fromTodo(dragged), ...dragged.subtasks];
    setState(() {
      final latestTarget = _todos[targetIndex];
      _todos[targetIndex] = latestTarget.copyWith(
        subtasks: [...moved, ...latestTarget.subtasks],
      );
      _todos.removeAt(draggedIndex);
      _expandedSubtaskTodoIds.add(target.id);
    });
    await _savePanelData();
  }

  Future<void> _promoteSubtask(
    TodoSubtaskDragData drag,
    TodoEntry target, {
    required bool after,
  }) async {
    final next = List<TodoEntry>.of(_todos);
    if (!promoteTodoSubtask(
      next,
      drag,
      targetTodoId: target.id,
      after: after,
      newTodoId: _nextTodoId++,
      allowSameParent: true,
    )) {
      return;
    }
    setState(() {
      _todos
        ..clear()
        ..addAll(next);
    });
    await _savePanelData();
  }

  Future<void> _moveSubtask(
    TodoSubtaskDragData drag, {
    required int targetParentId,
    String? targetSubtaskId,
    bool after = false,
  }) async {
    final next = List<TodoEntry>.of(_todos);
    if (!moveTodoSubtask(
      next,
      drag,
      targetParentId: targetParentId,
      targetSubtaskId: targetSubtaskId,
      after: after,
    )) {
      return;
    }
    setState(() {
      _todos
        ..clear()
        ..addAll(next);
      _expandedSubtaskTodoIds.add(targetParentId);
    });
    await _savePanelData();
  }

  Future<void> _acceptTodoDrop(
    Object data,
    TodoEntry target, {
    required bool after,
  }) async {
    if (data is TodoSubtaskDragData) {
      await _promoteSubtask(data, target, after: after);
    } else if (data is TodoEntry) {
      await _dropTodo(
        data,
        _section == _PanelSection.today
            ? DateTime.now()
            : _startOfDay(target.dueAt ?? target.createdAt),
        target.completedAt != null,
        after: after ? target : null,
        before: after ? null : target,
        preserveDueAt: _section == _PanelSection.today,
      );
    }
  }

  Future<void> _showTodoMenu(TodoEntry todo, Offset globalPosition) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final position = overlay.globalToLocal(globalPosition);
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromSize(
        Rect.fromLTWH(position.dx, position.dy, 0, 0),
        overlay.size,
      ),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(3)),
      ),
      items: [
        if (todo.completedAt == null)
          const PopupMenuItem(
            value: 'recurrence',
            height: 36,
            child: Text('编辑循环'),
          ),
        if (todo.completedAt == null)
          const PopupMenuItem(
            value: 'dueDate',
            height: 36,
            child: Text('编辑截止日期'),
          ),
        if (todo.completedAt == null)
          const PopupMenuItem(
            value: 'reminder',
            height: 36,
            child: Text('编辑提醒'),
          ),
        if (todo.completedAt == null)
          const PopupMenuItem(value: 'edit', height: 36, child: Text('编辑')),
        const PopupMenuItem(value: 'delete', height: 36, child: Text('删除')),
      ],
    );
    if (selected == 'edit' && mounted) await _startEditing(todo);
    if (selected == 'delete' && mounted) await _requestDeleteTodo(todo);
    if (mounted &&
        selected != null &&
        ['recurrence', 'dueDate', 'reminder'].contains(selected)) {
      await _editTodoProperty(todo, selected, globalPosition);
    }
  }

  Future<void> _editTodoProperty(
    TodoEntry todo,
    String selected,
    Offset globalPosition,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final position = overlay.globalToLocal(globalPosition);
    if (selected == 'recurrence' && mounted) {
      final value = await showMenu<TodoRecurrence>(
        context: context,
        position: RelativeRect.fromSize(
          Rect.fromLTWH(position.dx, position.dy, 0, 0),
          overlay.size,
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
                child: Text(todoRecurrenceLabel(item)),
              ),
            )
            .toList(),
      );
      if (value != null) await _setTodoRecurrence(todo, value);
    }
    if (selected == 'dueDate' && mounted) {
      final value = await showMenu<String>(
        context: context,
        position: RelativeRect.fromSize(
          Rect.fromLTWH(position.dx, position.dy, 0, 0),
          overlay.size,
        ),
        items: [
          const PopupMenuItem(value: 'today', child: Text('今天')),
          const PopupMenuItem(value: 'tomorrow', child: Text('明天')),
          const PopupMenuItem(value: 'nextWeek', child: Text('下周')),
          const PopupMenuItem(value: 'custom', child: Text('自定义日期')),
          if (todo.dueAt != null)
            const PopupMenuItem(value: 'clear', child: Text('移除截止日期')),
        ],
      );
      if (!mounted || value == null) return;
      if (value == 'clear') {
        final index = _todos.indexWhere((item) => item.id == todo.id);
        setState(
          () => _todos[index] = _todos[index].copyWith(
            clearDueAt: true,
            dueAtSource: TodoDueAtSource.user,
            clearRemindedAt: true,
            nextTodoUserModified: todo.generatedFromTodoId != null,
          ),
        );
        await _savePanelData();
        return;
      }
      DateTime? date;
      final now = DateTime.now();
      if (value == 'today') date = now;
      if (value == 'tomorrow') date = now.add(const Duration(days: 1));
      if (value == 'nextWeek') date = now.add(const Duration(days: 7));
      if (value == 'custom') {
        if (!mounted) return;
        final picked = await showPanelDateTimePicker(
          context: context,
          initialDateTime:
              todo.dueAt ?? DateTime.now().add(const Duration(days: 1)),
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
          showTime: false,
          anchor: _lastPointerPosition,
        );
        if (picked == null || !mounted) return;
        date = DateTime(
          picked.year,
          picked.month,
          picked.day,
          picked.hour,
          picked.minute,
          59,
        );
      }
      final index = _todos.indexWhere((item) => item.id == todo.id);
      if (date != null && index >= 0) {
        setState(
          () => _todos[index] = _todos[index].copyWith(
            dueAt: value == 'custom' ? date! : _endOfDay(date!),
            dueAtSource: TodoDueAtSource.user,
            clearRemindedAt: true,
            nextTodoUserModified: todo.generatedFromTodoId != null,
          ),
        );
        await _savePanelData();
      }
    }
    if (selected == 'reminder' && mounted) {
      final offset = await showMenu<String>(
        context: context,
        position: RelativeRect.fromSize(
          Rect.fromLTWH(position.dx, position.dy, 0, 0),
          overlay.size,
        ),
        items: [
          PopupMenuItem(
            value: 'later',
            child: Text('今天晚些时候（${_laterReminderLabel()}）'),
          ),
          PopupMenuItem(value: 'tomorrow', child: Text('明天 9:00')),
          PopupMenuItem(value: 'nextWeek', child: Text('下周 9:00')),
          PopupMenuItem(value: 'custom', child: Text('自定义日期和时间')),
          if (todo.reminderEnabled)
            const PopupMenuItem(value: 'clear', child: Text('移除提醒')),
        ],
      );
      if (!mounted || offset == null) return;
      if (offset == 'clear') {
        final index = _todos.indexWhere((item) => item.id == todo.id);
        setState(
          () => _todos[index] = _todos[index].copyWith(
            reminderEnabled: false,
            clearRemindedAt: true,
          ),
        );
        await _savePanelData();
        return;
      }
      await _setReminderPreset(todo: todo, value: offset);
    }
  }

  Future<void> _savePanelData() async {
    final base = _persistedData;
    if (base == null) throw StateError('Todo data has not finished loading.');
    final committed = await _PanelDataStore.mergeAndSave(
      base: base,
      desired: _PanelData(
        todos: List.unmodifiable(_todos),
        launchAtStartup: _launchAtStartup,
        exitTrayOnPetExit: _exitTrayOnPetExit,
        skipTodoDeleteConfirmation: _skipTodoDeleteConfirmation,
        bubbleVisibleByDefault: _bubbleVisibleByDefault,
        autoUpdate: _autoUpdate,
      ),
    );
    if (!mounted) return;
    setState(() {
      _persistedData = committed;
      _todoRefreshPending = false;
      _todos
        ..clear()
        ..addAll(committed.todos);
      _nextTodoId =
          _todos.fold<int>(
            0,
            (maxId, todo) => todo.id > maxId ? todo.id : maxId,
          ) +
          1;
      _launchAtStartup = committed.launchAtStartup;
      _exitTrayOnPetExit = committed.exitTrayOnPetExit;
      _skipTodoDeleteConfirmation = committed.skipTodoDeleteConfirmation;
      _bubbleVisibleByDefault = committed.bubbleVisibleByDefault;
      _autoUpdate = committed.autoUpdate;
    });
  }

  Future<void> _setLaunchAtStartup(bool value) async {
    if (_updatingStartup) return;
    setState(() => _updatingStartup = true);
    try {
      await _WindowsStartup.setEnabled(value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('无法更新开机启动设置')));
      }
      return;
    } finally {
      if (mounted) setState(() => _updatingStartup = false);
    }
    if (!mounted) return;
    setState(() => _launchAtStartup = value);
    await _savePanelData();
  }

  Future<void> _setBubbleVisibleByDefault(bool value) async {
    setState(() => _bubbleVisibleByDefault = value);
    await _savePanelData();
  }

  Future<void> _setAutoUpdate(bool value) async {
    setState(() => _autoUpdate = value);
    await _savePanelData();
  }

  Future<void> _checkForUpdateManually() async {
    if (_checkingForUpdate) return;
    setState(() => _checkingForUpdate = true);
    final update = await _UpdateService.check();
    if (!mounted) return;
    setState(() => _checkingForUpdate = false);
    if (update == null) {
      await showDialog<void>(
        context: context,
        builder: (context) => _UpdateDialog(
          message: '当前版本 v$_remielleVersion 已是最新版本。',
          primaryLabel: '确定',
          onPrimary: () => Navigator.pop(context),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => _UpdateDialog(
        message: '发现新版本 v${update.version}，是否立即下载并更新？',
        primaryLabel: '立即更新',
        secondaryLabel: '暂不更新',
        onPrimary: () => Navigator.pop(context, true),
        onSecondary: () => Navigator.pop(context, false),
      ),
    );
    if (confirmed != true || !mounted) return;

    // The desktop pet owns the single download task and its progress UI.
    try {
      await _UpdateService.requestFromControlPanel(update);
      exit(0);
    } catch (error) {
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => _UpdateDialog(
          title: '更新失败',
          message: '无法开始更新：$error',
          primaryLabel: '确定',
          onPrimary: () => Navigator.pop(context),
        ),
      );
    }
  }

  Future<void> _setExitTrayOnPetExit(bool value) async {
    setState(() => _exitTrayOnPetExit = value);
    await _savePanelData();
  }

  Future<void> _setSkipTodoDeleteConfirmation(bool value) async {
    setState(() => _skipTodoDeleteConfirmation = value);
    await _savePanelData();
  }

  @override
  Future<void> onWindowClose() => _closePanel();

  Future<void> _closePanel() async {
    if (_closing) return;
    _closing = true;
    if (_editingTodoId != null) {
      _finishEditing();
    } else if (_editingSubtaskId != null) {
      await _finishEditingSubtask();
    } else {
      _endInputSession();
    }
    final latest = await _PanelDataStore.load();
    if (mounted) {
      setState(() {
        _todos
          ..clear()
          ..addAll(latest.todos);
      });
    }
    await _savePanelData();
    if (!_isFlutterTest) {
      await _sendPetEvent('panelClosed');
      await windowManager.destroy();
      exit(0);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Listener(
      onPointerDown: (event) => _lastPointerPosition = event.position,
      onPointerHover: (event) => _lastPointerPosition = event.position,
      child: Row(
        children: [
          _NavigationPane(
            selected: _section,
            counts: _navigationCounts(),
            onSelected: (section) {
              final sectionChanged = section != _section;
              if (_editingTodoId != null) _finishEditing();
              if (_editingSubtaskId != null) _finishEditingSubtask();
              setState(() {
                _section = section;
                if (sectionChanged) _selectedTodoId = null;
              });
            },
          ),
          const VerticalDivider(
            width: 1,
            thickness: 1,
            color: Color(0xffe5e7eb),
          ),
          Expanded(
            child: switch (_section) {
              _PanelSection.today ||
              _PanelSection.earlier ||
              _PanelSection.planned ||
              _PanelSection.completed => _buildTaskWorkspace(),
              _PanelSection.settings => _buildSettingsPage(),
              _PanelSection.help => _buildHelpPage(),
            },
          ),
          if (_selectedTodo != null) ...[
            const VerticalDivider(
              width: 1,
              thickness: 1,
              color: Color(0xffe5e7eb),
            ),
            SizedBox(width: 320, child: _buildTodoDetails(_selectedTodo!)),
          ],
        ],
      ),
    ),
  );

  TodoEntry? get _selectedTodo => _selectedTodoId == null
      ? null
      : _todos.cast<TodoEntry?>().firstWhere(
          (todo) => todo?.id == _selectedTodoId,
          orElse: () => null,
        );

  Future<void> _toggleTodoDetails(TodoEntry todo) async {
    if (_editingTodoId != null) _finishEditing();
    if (_editingSubtaskId != null) await _finishEditingSubtask();
    if (!mounted) return;
    setState(
      () => _selectedTodoId = _selectedTodoId == todo.id ? null : todo.id,
    );
  }

  Future<void> _closeTodoDetails() async {
    if (_editingTodoId != null) _finishEditing();
    if (_editingSubtaskId != null) await _finishEditingSubtask();
    if (mounted) setState(() => _selectedTodoId = null);
  }

  Map<_PanelSection, int> _navigationCounts() {
    final today = _startOfDay(DateTime.now());
    return {
      _PanelSection.today: todayPanelTodos(_todos, today).length,
      _PanelSection.earlier: earlierTodos(_todos, today).length,
      _PanelSection.planned: plannedTodos(_todos, today).length,
      _PanelSection.completed: _todos
          .where((todo) => todo.completedAt != null)
          .length,
    };
  }

  Widget _buildTaskWorkspace() => _buildTodoPage();

  Widget _buildTodoPage() => GestureDetector(
    key: const ValueKey('todo-blank-add-area'),
    behavior: HitTestBehavior.opaque,
    onTap: () {
      if (_editingTodoId != null) {
        _finishEditing();
      } else if (_editingSubtaskId != null) {
        _finishEditingSubtask();
      } else {
        _addTodo();
      }
    },
    child: Padding(
      padding: EdgeInsets.fromLTRB(_selectedTodo == null ? 36 : 24, 32, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PageHeader(title: _sectionLabel, subtitle: ''),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('todo-input'),
                        controller: _todoController,
                        focusNode: _todoFocusNode,
                        cursorWidth: _panelCursorWidth,
                        style: const TextStyle(fontSize: 14),
                        decoration: InputDecoration(
                          fillColor: Colors.white,
                          hoverColor: Colors.white,
                          constraints: const BoxConstraints(
                            minHeight: 48,
                            maxHeight: 48,
                          ),
                          suffixIconConstraints: _todoController.text.isEmpty
                              ? null
                              : const BoxConstraints(minHeight: 48),
                          suffixIcon: _todoController.text.isEmpty
                              ? null
                              : Padding(
                                  key: const ValueKey('todo-input-actions'),
                                  padding: const EdgeInsets.only(right: 8),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _RecurrenceInputButton(
                                        key: const ValueKey(
                                          'todo-recurrence-button',
                                        ),
                                        visible: true,
                                        value: _newTodoRecurrence,
                                        onChanged: (value) => setState(() {
                                          _newTodoRecurrence = value;
                                          if (value != TodoRecurrence.none &&
                                              _newTodoDueAt == null) {
                                            _newTodoDueAt = _defaultTodoDueDate(
                                              DateTime.now(),
                                              value,
                                            );
                                          }
                                        }),
                                      ),
                                      const SizedBox(width: 5),
                                      _TodoInputIconButton(
                                        key: const ValueKey(
                                          'todo-due-date-button',
                                        ),
                                        tooltip: '截止日期',
                                        onPressed: _pickNewTodoDueDate,
                                        icon: LucideIcons.calendarDays300,
                                      ),
                                      const SizedBox(width: 5),
                                      _TodoInputMenuButton<String>(
                                        key: const ValueKey(
                                          'todo-reminder-button',
                                        ),
                                        tooltip: '提醒',
                                        onSelected: (value) =>
                                            _setReminderPreset(value: value),
                                        itemBuilder: (_) => [
                                          PopupMenuItem(
                                            value: 'later',
                                            child: Text(
                                              '今天晚些时候（${_laterReminderLabel()}）',
                                            ),
                                          ),
                                          const PopupMenuItem(
                                            value: 'tomorrow',
                                            child: Text('明天 9:00'),
                                          ),
                                          const PopupMenuItem(
                                            value: 'nextWeek',
                                            child: Text('下周 9:00'),
                                          ),
                                          const PopupMenuItem(
                                            value: 'custom',
                                            child: Text('自定义日期和时间'),
                                          ),
                                        ],
                                        icon:
                                            _newTodoReminderOffsetMinutes ==
                                                null
                                            ? LucideIcons.bell300
                                            : LucideIcons.bellRing300,
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _addTodo(),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox.square(
                dimension: 48,
                child: IconButton(
                  key: const ValueKey('add-todo-button'),
                  tooltip: '添加 Todo',
                  style: IconButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: const Color(0xff0078d4),
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(8)),
                    ),
                  ),
                  onPressed: _addTodo,
                  icon: const Icon(LucideIcons.plus300, size: 19),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Expanded(child: _buildTodoArchiveList()),
        ],
      ),
    ),
  );

  String get _sectionLabel => switch (_section) {
    _PanelSection.today => '今天',
    _PanelSection.earlier => '较早前',
    _PanelSection.planned => '计划',
    _PanelSection.completed => '已完成',
    _PanelSection.settings => '设置',
    _PanelSection.help => '使用说明',
  };

  Widget _buildTodoArchiveList() {
    final today = _startOfDay(DateTime.now());
    final children = <Widget>[];
    if (_section == _PanelSection.today) {
      final open =
          todayPanelTodos(
              _todos,
              today,
            ).where((todo) => todo.completedAt == null).toList()
            ..sort((a, b) => todoSortAt(a).compareTo(todoSortAt(b)));
      final done =
          todayPanelTodos(
              _todos,
              today,
            ).where((todo) => todo.completedAt != null).toList()
            ..sort((a, b) => todoSortAt(a).compareTo(todoSortAt(b)));
      children.addAll(open.map((todo) => _buildTodoRow(todo, compact: true)));
      if (done.isNotEmpty) {
        children.add(const SizedBox(height: 12));
        children.add(_buildTodoSectionHeader('已完成  ${done.length}'));
        children.addAll(
          done.map(
            (todo) => _buildTodoRow(todo, completed: true, compact: true),
          ),
        );
      }
    } else if (_section == _PanelSection.earlier) {
      final overdue = earlierTodos(_todos, today)
        ..sort((a, b) => b.dueAt!.compareTo(a.dueAt!));
      children.addAll(
        overdue.map((todo) => _buildTodoRow(todo, compact: true)),
      );
    } else if (_section == _PanelSection.planned) {
      final planned = plannedTodos(_todos, today)
        ..sort((a, b) => a.dueAt!.compareTo(b.dueAt!));
      children.addAll(_buildPlannedTodoWidgets(planned).skip(1));
    } else {
      final completed = _groupTodosByCompletedDay(
        _todos.where((todo) => todo.completedAt != null),
      );
      _addArchiveGroups(
        children,
        completed,
        completed: true,
        expandedDays: _expandedArchiveDays,
      );
      if (completed.isEmpty) children.add(const _TodoEmptyState('还没有已完成任务'));
    }

    return Scrollbar(
      controller: _todoScrollController,
      thickness: 5,
      radius: const Radius.circular(3),
      child: ListView(
        controller: _todoScrollController,
        padding: const EdgeInsets.only(right: 16),
        children: children,
      ),
    );
  }

  List<Widget> _buildPlannedTodoWidgets(List<TodoEntry> planned) {
    final children = <Widget>[_buildTodoSectionHeader('计划')];
    final groups = <DateTime, List<TodoEntry>>{};
    for (final todo in planned) {
      final day = _startOfDay(todo.dueAt ?? todo.createdAt);
      (groups[day] ??= <TodoEntry>[]).add(todo);
    }
    final days = groups.keys.toList()..sort();
    for (final day in days) {
      final todos = groups[day]!
        ..sort((a, b) => todoSortAt(a).compareTo(todoSortAt(b)));
      final expanded =
          _expandedPlannedDays.contains(day) ||
          !day.isAfter(
            _startOfDay(DateTime.now()).add(const Duration(days: 7)),
          );
      children.add(
        _buildArchiveDayHeader(
          day,
          todos.length,
          completed: false,
          expanded: expanded,
          onExpandedChanged: (value) => setState(() {
            value
                ? _expandedPlannedDays.add(day)
                : _expandedPlannedDays.remove(day);
          }),
        ),
      );
      if (expanded) {
        children.addAll(
          todos.map((todo) => _buildTodoRow(todo, compact: true)),
        );
      }
    }
    if (planned.isEmpty) children.add(const _TodoEmptyState('暂无未来计划'));
    return children;
  }

  Map<DateTime, List<TodoEntry>> _groupTodosByCompletedDay(
    Iterable<TodoEntry> todos,
  ) {
    final groups = <DateTime, List<TodoEntry>>{};
    for (final todo in todos) {
      final day = _startOfDay(todo.completedAt ?? todo.createdAt);
      (groups[day] ??= <TodoEntry>[]).add(todo);
    }
    return groups;
  }

  void _addArchiveGroups(
    List<Widget> children,
    Map<DateTime, List<TodoEntry>> groups, {
    required bool completed,
    required Set<DateTime> expandedDays,
  }) {
    final days = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final day in days) {
      final todos = groups[day]!
        ..sort((a, b) => todoSortAt(a).compareTo(todoSortAt(b)));
      final expanded =
          expandedDays.contains(day) ||
          (completed && _isSameDay(day, _startOfDay(DateTime.now())));
      children.add(
        _buildArchiveDayHeader(
          day,
          todos.length,
          completed: completed,
          expanded: expanded,
          onExpandedChanged: (value) => setState(() {
            value ? expandedDays.add(day) : expandedDays.remove(day);
          }),
        ),
      );
      if (expanded) {
        children.addAll(
          todos.map(
            (todo) => _buildTodoRow(todo, completed: completed, compact: true),
          ),
        );
      }
    }
  }

  Widget _buildTodoSectionHeader(String title) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 8),
      const Divider(height: 1, color: Color(0xffcfcfcf)),
    ],
  );

  Widget _buildArchiveDayHeader(
    DateTime day,
    int count, {
    required bool completed,
    required bool expanded,
    required ValueChanged<bool> onExpandedChanged,
  }) => DragTarget<TodoEntry>(
    onAcceptWithDetails: (details) => _dropTodo(details.data, day, completed),
    builder: (context, candidates, rejected) => InkWell(
      key: ValueKey(
        '${completed ? 'archive' : 'incomplete-archive'}-day-${_formatTodoDate(day)}',
      ),
      onTap: () => onExpandedChanged(!expanded),
      child: Container(
        color: candidates.isEmpty ? null : const Color(0x220067c0),
        padding: const EdgeInsets.only(top: 10, bottom: 5),
        child: Row(
          children: [
            Icon(
              expanded ? Icons.arrow_drop_down : Icons.arrow_right,
              size: 17,
              color: const Color(0xff666666),
            ),
            const SizedBox(width: 2),
            Text(
              _formatTodoDate(day),
              style: const TextStyle(
                color: Color(0xff666666),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '$count',
              style: const TextStyle(color: Color(0xff888888), fontSize: 11),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildTodoRow(
    TodoEntry todo, {
    bool completed = false,
    bool compact = false,
  }) => Column(
    children: [
      DragTarget<Object>(
        onWillAcceptWithDetails: (details) =>
            (details.data is TodoEntry &&
                (details.data as TodoEntry).id != todo.id) ||
            details.data is TodoSubtaskDragData,
        onAcceptWithDetails: (details) =>
            _acceptTodoDrop(details.data, todo, after: false),
        builder: (context, candidates, rejected) => SizedBox(
          height: candidates.isEmpty ? (compact ? 3 : 8) : 28,
          width: double.infinity,
          child: candidates.isEmpty
              ? null
              : const DecoratedBox(
                  decoration: BoxDecoration(color: Color(0x220067c0)),
                  child: SizedBox.expand(),
                ),
        ),
      ),
      DragTarget<Object>(
        onWillAcceptWithDetails: (details) =>
            !completed &&
            ((details.data is TodoEntry &&
                    (details.data as TodoEntry).id != todo.id) ||
                details.data is TodoSubtaskDragData),
        onAcceptWithDetails: (details) => details.data is TodoSubtaskDragData
            ? _moveSubtask(
                details.data as TodoSubtaskDragData,
                targetParentId: todo.id,
              )
            : _makeSubtask(details.data as TodoEntry, todo),
        builder: (context, candidates, rejected) => Stack(
          children: [
            _buildTodoRowBody(todo, completed: completed, titleDraggable: true),
            if (candidates.isNotEmpty)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0x220078d4),
                    border: Border.all(
                      color: const Color(0xff0078d4),
                      width: 2,
                    ),
                  ),
                  child: const Center(
                    child: Text(
                      '放到这里成为子项',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xff005a9e),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
      if (todo.subtasks.isNotEmpty && _expandedSubtaskTodoIds.contains(todo.id))
        _buildControlPanelSubtasks(todo, completed),
      if (!completed && _addingSubtaskTodoId == todo.id)
        _buildControlPanelSubtaskEditor(todo),
      DragTarget<Object>(
        onWillAcceptWithDetails: (details) =>
            (details.data is TodoEntry &&
                (details.data as TodoEntry).id != todo.id) ||
            details.data is TodoSubtaskDragData,
        onAcceptWithDetails: (details) =>
            _acceptTodoDrop(details.data, todo, after: true),
        builder: (context, candidates, rejected) => SizedBox(
          height: candidates.isEmpty ? (compact ? 3 : 8) : 28,
          width: double.infinity,
          child: candidates.isEmpty
              ? null
              : const DecoratedBox(
                  decoration: BoxDecoration(color: Color(0x220067c0)),
                  child: SizedBox.expand(),
                ),
        ),
      ),
    ],
  );

  Widget _buildTodoMetadata(TodoEntry todo) {
    final metadata = <Widget>[];
    if (todo.subtasks.isNotEmpty) {
      metadata.add(
        Text(
          '${todo.subtasks.where((item) => item.isCompleted).length}/${todo.subtasks.length}',
          style: const TextStyle(fontSize: 12, color: Color(0xff6b7280)),
        ),
      );
    }
    if (todo.recurrence != TodoRecurrence.none) {
      metadata.add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              todoRecurrenceLabel(todo.recurrence),
              style: const TextStyle(fontSize: 12, color: Color(0xff6b7280)),
            ),
            const SizedBox(width: 4),
            _RecurrenceInputButton(
              visible: true,
              value: todo.recurrence,
              onChanged: (value) => _setTodoRecurrence(todo, value),
            ),
          ],
        ),
      );
    }
    if (todo.dueAt != null) {
      metadata.add(
        Text(
          key: ValueKey('todo-due-at-${todo.id}'),
          '截止 ${_formatTodoDateTime(todo.dueAt!)}',
          style: const TextStyle(fontSize: 12, color: Color(0xff6b7280)),
        ),
      );
    }

    if (metadata.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: metadata,
      ),
    );
  }

  Widget _buildTodoRowBody(
    TodoEntry todo, {
    required bool completed,
    bool titleDraggable = false,
  }) => MouseRegion(
    key: ValueKey('todo-row-${todo.id}'),
    cursor: SystemMouseCursors.basic,
    onEnter: (_) => setState(() => _hoveredTodoId = todo.id),
    onExit: (_) {
      if (_hoveredTodoId == todo.id) setState(() => _hoveredTodoId = null);
    },
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        key: ValueKey('todo-row-background-${todo.id}'),
        duration: const Duration(milliseconds: 100),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          color: _hoveredTodoId == todo.id
              ? const Color(0xfff3f4f6)
              : Colors.white,
          boxShadow: _hoveredTodoId == todo.id
              ? const [
                  BoxShadow(
                    color: Color(0x08000000),
                    blurRadius: 3,
                    offset: Offset(0, 1),
                  ),
                ]
              : const [],
        ),
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (todo.subtasks.isNotEmpty)
              SizedBox.square(
                dimension: 26,
                child: IconButton(
                  key: ValueKey('toggle-subtasks-${todo.id}'),
                  tooltip: _expandedSubtaskTodoIds.contains(todo.id)
                      ? '收起子项'
                      : '展开子项',
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(6)),
                    ),
                  ),
                  onPressed: () => setState(() {
                    if (!_expandedSubtaskTodoIds.add(todo.id)) {
                      _expandedSubtaskTodoIds.remove(todo.id);
                    }
                  }),
                  icon: Icon(
                    _expandedSubtaskTodoIds.contains(todo.id)
                        ? LucideIcons.chevronDown300
                        : LucideIcons.chevronRight300,
                    size: 14,
                  ),
                ),
              )
            else
              const SizedBox(width: 26),
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: _TodoCheckControl(
                key: ValueKey('todo-checkbox-${todo.id}'),
                value: completed,
                onChanged: () =>
                    completed ? _restoreTodo(todo) : _completeTodo(todo),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => unawaited(_toggleTodoDetails(todo)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (!completed &&
                          _editingTodoId == todo.id &&
                          _selectedTodoId != todo.id)
                        TextField(
                          key: ValueKey('edit-todo-input-${todo.id}'),
                          controller: _editController,
                          focusNode: _editFocusNode,
                          cursorWidth: _panelCursorWidth,
                          style: const TextStyle(fontSize: 14),
                          decoration: InputDecoration(
                            isDense: true,
                            border: const OutlineInputBorder(
                              borderSide: BorderSide(color: Color(0xffd1d5db)),
                            ),
                            enabledBorder: const OutlineInputBorder(
                              borderSide: BorderSide(color: Color(0xffd1d5db)),
                            ),
                            focusedBorder: const OutlineInputBorder(
                              borderSide: BorderSide(color: Color(0xff0078d4)),
                            ),
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                          ),
                          textInputAction: TextInputAction.done,
                          minLines: 1,
                          maxLines: null,
                          onSubmitted: (_) => _finishEditing(),
                        )
                      else
                        _buildControlPanelTodoTitle(
                          todo,
                          completed,
                          draggable: titleDraggable,
                        ),
                      _buildTodoMetadata(todo),
                    ],
                  ),
                ),
              ),
            ),
            if (!completed)
              SizedBox.square(
                dimension: 30,
                child: IconButton(
                  key: ValueKey('add-subtask-${todo.id}'),
                  tooltip: '添加子项',
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(6)),
                    ),
                  ),
                  onPressed: () => _addSubtask(todo),
                  icon: const Icon(LucideIcons.plus300, size: 17),
                ),
              ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    ),
  );

  Widget _buildTodoDetails(TodoEntry todo) => Material(
    key: const ValueKey('todo-details'),
    color: const Color(0xfff7f8fa),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 12, 8),
            child: IconButton(
              key: const ValueKey('close-todo-details'),
              tooltip: '关闭详情',
              onPressed: () => unawaited(_closeTodoDetails()),
              icon: const Icon(LucideIcons.x300, size: 16),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            key: ValueKey('todo-details-scroll-${todo.id}'),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              _TodoDetailSection(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: _TodoCheckControl(
                            key: ValueKey('detail-todo-checkbox-${todo.id}'),
                            value: todo.completedAt != null,
                            dimension: 20,
                            onChanged: () => todo.completedAt == null
                                ? _completeTodo(todo)
                                : _restoreTodo(todo),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child:
                              todo.completedAt == null &&
                                  _editingTodoId == todo.id
                              ? TextField(
                                  key: ValueKey('edit-todo-input-${todo.id}'),
                                  controller: _editController,
                                  focusNode: _editFocusNode,
                                  autofocus: true,
                                  cursorWidth: _panelCursorWidth,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    height: 1.6,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                  minLines: 1,
                                  maxLines: null,
                                  textInputAction: TextInputAction.done,
                                  onSubmitted: (_) => _finishEditing(),
                                  onTapOutside: (_) => _finishEditing(),
                                )
                              : GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: todo.completedAt == null
                                      ? () => _startEditing(todo)
                                      : null,
                                  child: Text(
                                    todo.title,
                                    style: TextStyle(
                                      fontSize: 17,
                                      height: 1.6,
                                      fontWeight: FontWeight.w500,
                                      color: todo.completedAt == null
                                          ? const Color(0xff202832)
                                          : const Color(0xff737b86),
                                      decoration: todo.completedAt == null
                                          ? null
                                          : TextDecoration.lineThrough,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                    if (todo.completedAt != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        '完成于 ${_formatTodoDateTime(todo.completedAt!)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xff737b86),
                        ),
                      ),
                    ],
                    if (todo.subtasks.isNotEmpty) ...[
                      const Divider(height: 28, color: Color(0xffedf0f3)),
                      ...todo.subtasks.map(
                        (item) => InkWell(
                          key: ValueKey('detail-subtask-${item.id}'),
                          borderRadius: BorderRadius.circular(6),
                          onTap: todo.completedAt == null
                              ? () => _toggleSubtask(todo, item)
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 1),
                                  child: _TodoCheckControl(
                                    key: ValueKey(
                                      'detail-subtask-check-${item.id}',
                                    ),
                                    dimension: 14,
                                    value: item.isCompleted,
                                    onChanged: todo.completedAt == null
                                        ? () => _toggleSubtask(todo, item)
                                        : null,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    item.title,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.5,
                                      color: item.isCompleted
                                          ? const Color(0xff737b86)
                                          : const Color(0xff374151),
                                      decoration: item.isCompleted
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _TodoDetailSection(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    _detailLine(
                      todo,
                      'dueDate',
                      LucideIcons.calendarDays300,
                      '截止日期',
                      todo.dueAt == null
                          ? '未设置'
                          : _formatTodoDateTime(todo.dueAt!),
                      active: todo.dueAt != null,
                    ),
                    const Divider(height: 1, color: Color(0xffedf0f3)),
                    _detailLine(
                      todo,
                      'reminder',
                      LucideIcons.bell300,
                      '提醒',
                      !todo.reminderEnabled
                          ? '未设置'
                          : todo.reminderAt == null
                          ? '提前 ${todo.reminderOffsetMinutes ?? 0} 分钟'
                          : _formatTodoDateTime(todo.reminderAt!),
                      active: todo.reminderEnabled,
                    ),
                    const Divider(height: 1, color: Color(0xffedf0f3)),
                    _detailLine(
                      todo,
                      'recurrence',
                      LucideIcons.repeat300,
                      '重复',
                      todo.recurrence == TodoRecurrence.none
                          ? '不重复'
                          : todoRecurrenceLabel(todo.recurrence),
                      active: todo.recurrence != TodoRecurrence.none,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xffe5e7eb))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (todo.completedAt != null) ...[
                OutlinedButton.icon(
                  onPressed: () => _restoreTodo(todo),
                  icon: const Icon(LucideIcons.undo2300, size: 16),
                  label: const Text('撤销完成'),
                ),
                const SizedBox(height: 8),
              ],
              if (todo.completedAt == null &&
                  todo.dueAt != null &&
                  todo.dueAt!.isBefore(_startOfDay(DateTime.now()))) ...[
                OutlinedButton.icon(
                  onPressed: () => _moveTodoToToday(todo),
                  icon: const Icon(LucideIcons.calendarCheck300, size: 16),
                  label: const Text('移至今天'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                key: const ValueKey('detail-delete-todo'),
                onPressed: () => _requestDeleteTodo(todo),
                icon: const Icon(LucideIcons.trash2300, size: 16),
                label: const Text('删除任务'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xffb42318),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _detailLine(
    TodoEntry todo,
    String property,
    IconData icon,
    String label,
    String value, {
    required bool active,
  }) => Builder(
    builder: (context) => InkWell(
      key: ValueKey('detail-$property'),
      borderRadius: BorderRadius.circular(6),
      onTap: () {
        final box = context.findRenderObject() as RenderBox;
        _editTodoProperty(
          todo,
          property,
          box.localToGlobal(Offset(0, box.size.height)),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 18, color: const Color(0xff737b86)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xff737b86),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: active
                          ? const Color(0xff374151)
                          : const Color(0xff737b86),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              LucideIcons.chevronRight300,
              size: 12,
              color: Color(0xff9098a3),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildControlPanelSubtasks(
    TodoEntry todo,
    bool parentCompleted,
  ) => Padding(
    padding: const EdgeInsets.only(top: 8, left: 38),
    child: Column(
      children: todo.subtasks
          .map(
            (subtask) => Column(
              children: [
                _buildSubtaskDropZone(todo, subtask, after: false),
                LongPressDraggable<TodoSubtaskDragData>(
                  data: TodoSubtaskDragData(
                    parentId: todo.id,
                    subtaskId: subtask.id,
                  ),
                  delay: const Duration(milliseconds: 180),
                  hapticFeedbackOnStart: false,
                  feedback: Material(
                    color: Colors.transparent,
                    child: Text(subtask.title),
                  ),
                  child: GestureDetector(
                    key: ValueKey('subtask-row-${todo.id}-${subtask.id}'),
                    behavior: HitTestBehavior.opaque,
                    onSecondaryTapDown: (details) =>
                        _showSubtaskMenu(todo, subtask, details.globalPosition),
                    onDoubleTap: parentCompleted || subtask.isCompleted
                        ? null
                        : () => _startEditingSubtask(todo, subtask),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: _TodoCheckControl(
                            key: ValueKey(
                              'subtask-checkbox-${todo.id}-${subtask.id}',
                            ),
                            dimension: 13,
                            value: subtask.isCompleted,
                            onChanged: parentCompleted
                                ? null
                                : () => _toggleSubtask(todo, subtask),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child:
                              _editingSubtaskParentId == todo.id &&
                                  _editingSubtaskId == subtask.id
                              ? TextField(
                                  key: ValueKey(
                                    'edit-subtask-input-${todo.id}-${subtask.id}',
                                  ),
                                  controller: _editController,
                                  focusNode: _editFocusNode,
                                  autofocus: true,
                                  style: const TextStyle(fontSize: 14),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    border: OutlineInputBorder(
                                      borderSide: BorderSide(
                                        color: Color(0xffd1d5db),
                                        width: 1,
                                      ),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderSide: BorderSide(
                                        color: Color(0xffd1d5db),
                                        width: 1,
                                      ),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderSide: BorderSide(
                                        color: Color(0xff0078d4),
                                        width: 1,
                                      ),
                                    ),
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                  ),
                                  textInputAction: TextInputAction.done,
                                  minLines: 1,
                                  maxLines: null,
                                  cursorWidth: _panelCursorWidth,
                                  onSubmitted: (_) => _finishEditingSubtask(),
                                  onTapOutside: (_) => _finishEditingSubtask(),
                                )
                              : Text(
                                  subtask.title,
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1.5,
                                    color:
                                        parentCompleted || subtask.isCompleted
                                        ? const Color(0xff9ca3af)
                                        : const Color(0xff1a1a1a),
                                    decoration:
                                        parentCompleted || subtask.isCompleted
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                _buildSubtaskDropZone(todo, subtask, after: true),
              ],
            ),
          )
          .toList(),
    ),
  );

  Widget _buildSubtaskDropZone(
    TodoEntry todo,
    TodoSubtask target, {
    required bool after,
  }) => DragTarget<Object>(
    onWillAcceptWithDetails: (details) => details.data is TodoSubtaskDragData,
    onAcceptWithDetails: (details) => _moveSubtask(
      details.data as TodoSubtaskDragData,
      targetParentId: todo.id,
      targetSubtaskId: target.id,
      after: after,
    ),
    builder: (context, candidates, rejected) => SizedBox(
      height: candidates.isEmpty ? 5 : 9,
      width: double.infinity,
      child: candidates.isEmpty
          ? null
          : const ColoredBox(color: Color(0x220067c0)),
    ),
  );

  Widget _buildControlPanelTodoTitle(
    TodoEntry todo,
    bool completed, {
    required bool draggable,
  }) {
    final title = GestureDetector(
      key: ValueKey('todo-title-${todo.id}'),
      behavior: HitTestBehavior.opaque,
      onSecondaryTapDown: (details) =>
          _showTodoMenu(todo, details.globalPosition),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          todo.title,
          softWrap: true,
          style: TextStyle(
            fontSize: 15,
            height: 1.5,
            color: completed
                ? const Color(0xff9ca3af)
                : const Color(0xff1a1a1a),
            decoration: completed
                ? TextDecoration.lineThrough
                : TextDecoration.none,
          ),
        ),
      ),
    );
    if (!draggable) return title;
    return LongPressDraggable<TodoEntry>(
      data: todo,
      delay: const Duration(milliseconds: 180),
      feedback: Material(
        color: Colors.transparent,
        child: _todoDragFeedback(todo, completed),
      ),
      child: title,
    );
  }

  Widget _buildControlPanelSubtaskEditor(TodoEntry todo) => Padding(
    padding: const EdgeInsets.only(top: 5, left: 38),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 3),
          child: SizedBox.square(
            dimension: 13,
            child: DecoratedBox(
              key: ValueKey('new-subtask-checkbox'),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.fromBorderSide(
                  BorderSide(color: Color(0xffd1d5db)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            key: ValueKey('new-subtask-input-${todo.id}'),
            autofocus: true,
            cursorWidth: _panelCursorWidth,
            onChanged: (value) => _pendingSubtaskTitle = value,
            onSubmitted: (value) => _createSubtask(todo, value),
            onTapOutside: (_) => _createSubtask(todo, _pendingSubtaskTitle),
            textInputAction: TextInputAction.done,
            style: const TextStyle(fontSize: 13),
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            ),
          ),
        ),
        const SizedBox(width: 30),
      ],
    ),
  );

  Widget _todoDragFeedback(TodoEntry todo, bool completed) => Container(
    width: 420,
    height: 52,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    color: const Color(0xffe9e9e9),
    alignment: Alignment.centerLeft,
    child: Text(
      todo.title,
      style: TextStyle(
        fontSize: 14,
        color: completed ? const Color(0xff777777) : const Color(0xff1a1a1a),
      ),
    ),
  );

  Widget _buildSettingsPage() => Padding(
    padding: const EdgeInsets.fromLTRB(36, 32, 36, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PageHeader(title: '设置', subtitle: ''),
        const SizedBox(height: 28),
        Expanded(
          child: ListView.separated(
            padding: EdgeInsets.zero,
            itemCount: 6,
            separatorBuilder: (_, _) => const SizedBox(height: 4),
            itemBuilder: (context, index) => [
              _SettingRow(
                title: '开机启动',
                subtitle: '登录 Windows 后自动启动 Remielle',
                control: Switch(
                  key: const ValueKey('startup-switch'),
                  value: _launchAtStartup,
                  onChanged: _updatingStartup ? null : _setLaunchAtStartup,
                ),
              ),
              _SettingRow(
                title: '自动更新',
                subtitle: '发现新版本后自动下载并安装，不再询问',
                control: Switch(
                  key: const ValueKey('auto-update-switch'),
                  value: _autoUpdate,
                  onChanged: _setAutoUpdate,
                ),
              ),
              _SettingRow(
                title: '启动时显示待办气泡',
                subtitle: '桌宠启动时默认显示待办气泡',
                control: Switch(
                  key: const ValueKey('bubble-default-switch'),
                  value: _bubbleVisibleByDefault,
                  onChanged: _setBubbleVisibleByDefault,
                ),
              ),
              _SettingRow(
                title: '退出时同时退出托盘',
                subtitle: '从桌宠右键菜单退出时，同时结束托盘进程',
                control: Switch(
                  key: const ValueKey('exit-tray-switch'),
                  value: _exitTrayOnPetExit,
                  onChanged: _setExitTrayOnPetExit,
                ),
              ),
              _SettingRow(
                title: '删除 Todo 时不再二次提醒',
                subtitle: '删除 Todo 时不显示确认窗口',
                control: Switch(
                  key: const ValueKey('skip-delete-confirmation-switch'),
                  value: _skipTodoDeleteConfirmation,
                  onChanged: _setSkipTodoDeleteConfirmation,
                ),
              ),
              _SettingRow(
                title: '软件更新',
                subtitle: '当前版本 v$_remielleVersion，手动检查 GitHub 最新版本',
                control: OutlinedButton.icon(
                  key: const ValueKey('check-update-button'),
                  onPressed: _checkingForUpdate
                      ? null
                      : _checkForUpdateManually,
                  icon: _checkingForUpdate
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.refreshCw300, size: 17),
                  label: const Text('检查更新'),
                ),
              ),
            ][index],
          ),
        ),
      ],
    ),
  );

  Future<void> _openGitHubRepository() async {
    const url = 'https://github.com/KawaiTsui/Remielle';
    try {
      if (!Platform.isWindows) return;
      await Process.start('explorer.exe', [
        url,
      ], mode: ProcessStartMode.detached);
    } on ProcessException {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('无法打开 GitHub 仓库')));
    }
  }

  Widget _buildHelpPage() => Padding(
    key: const ValueKey('help-page'),
    padding: const EdgeInsets.fromLTRB(36, 32, 36, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PageHeader(title: '使用说明', subtitle: ''),
        const SizedBox(height: 24),
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              const _HelpSection(
                icon: LucideIcons.mousePointer2300,
                title: '桌宠操作',
                items: [
                  '按住桌宠并拖动，可移动桌宠位置。',
                  '按住 Ctrl 后，在桌宠上长按鼠标左键并上下拖动，可在 50% 到 200% 之间等比缩放。',
                  '右键桌宠可打开菜单，用于显示或隐藏气泡、打开控制面板、切换鼠标穿透、置顶、恢复 100% 大小和退出。',
                ],
              ),
              const _HelpSection(
                icon: LucideIcons.messageCircle300,
                title: '气泡窗口',
                items: [
                  '气泡默认显示今天的待办任务，可通过右上角关闭按钮隐藏。',
                  '点击输入框可新建任务，并可设置截止日期、提醒和重复周期。',
                  '右键任务可编辑、设置截止日期、提醒、重复或删除。',
                  '长按任务并拖到其他任务的上方或下方，可调整排序。',
                  '拖动气泡窗口顶部边缘或上方两角，可调整窗口高度；窗口位置和高度会自动保存。',
                ],
              ),
              const _HelpSection(
                icon: LucideIcons.layoutPanelLeft300,
                title: '控制面板',
                items: [
                  'Todo 页面按“今天、较早前、计划、已完成”分类显示任务。',
                  '点击任务可查看详情、编辑标题、管理子任务、设置截止日期、提醒和重复周期。',
                  '支持每日、每周和每月重复；完成循环任务后会自动创建下一期任务。',
                  '长按并拖动任务可调整顺序，也可跨日期或在未完成和已完成区域之间移动。',
                  '设置页面可管理开机启动、默认显示气泡、退出行为、自动更新和删除确认。',
                ],
              ),
              const Divider(height: 32, color: Color(0xffe5e7eb)),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const ValueKey('github-repository-link'),
                  onPressed: _openGitHubRepository,
                  icon: const _GitHubIcon(
                    key: ValueKey('github-icon'),
                    size: 16,
                  ),
                  label: const Text('GitHub：KawaiTsui/Remielle'),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _TodoDetailSection extends StatelessWidget {
  const _TodoDetailSection({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: Color(0xffe9ecf0)),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class _NavigationPane extends StatelessWidget {
  const _NavigationPane({
    required this.selected,
    required this.onSelected,
    required this.counts,
  });

  final _PanelSection selected;
  final ValueChanged<_PanelSection> onSelected;
  final Map<_PanelSection, int> counts;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 196,
    child: ColoredBox(
      color: const Color(0xfff7f8fa),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 32, 0, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                'Remielle',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: Color(0xff111827),
                ),
              ),
            ),
            const SizedBox(height: 32),
            _NavigationItem(
              key: const ValueKey('todo-tab'),
              icon: LucideIcons.sun300,
              label: '今天',
              count: counts[_PanelSection.today] ?? 0,
              selected: selected == _PanelSection.today,
              onTap: () => onSelected(_PanelSection.today),
            ),
            const SizedBox(height: 4),
            _NavigationItem(
              key: const ValueKey('earlier-tab'),
              icon: LucideIcons.clock300,
              label: '较早前',
              count: counts[_PanelSection.earlier] ?? 0,
              selected: selected == _PanelSection.earlier,
              onTap: () => onSelected(_PanelSection.earlier),
            ),
            const SizedBox(height: 4),
            _NavigationItem(
              key: const ValueKey('planned-tab'),
              icon: LucideIcons.calendarDays300,
              label: '计划',
              count: counts[_PanelSection.planned] ?? 0,
              selected: selected == _PanelSection.planned,
              onTap: () => onSelected(_PanelSection.planned),
            ),
            const SizedBox(height: 4),
            _NavigationItem(
              key: const ValueKey('completed-tab'),
              icon: LucideIcons.circleCheck300,
              label: '已完成',
              count: counts[_PanelSection.completed] ?? 0,
              selected: selected == _PanelSection.completed,
              onTap: () => onSelected(_PanelSection.completed),
            ),
            const Spacer(),
            const Divider(
              height: 1,
              indent: 24,
              endIndent: 24,
              color: Color(0xffe5e7eb),
            ),
            const SizedBox(height: 8),
            _NavigationItem(
              key: const ValueKey('settings-tab'),
              icon: LucideIcons.settings300,
              label: '设置',
              selected: selected == _PanelSection.settings,
              onTap: () => onSelected(_PanelSection.settings),
            ),
            const SizedBox(height: 4),
            _NavigationItem(
              key: const ValueKey('help-tab'),
              icon: LucideIcons.circleHelp300,
              label: '使用说明',
              selected: selected == _PanelSection.help,
              onTap: () => onSelected(_PanelSection.help),
            ),
          ],
        ),
      ),
    ),
  );
}

class _HelpSection extends StatelessWidget {
  const _HelpSection({
    required this.icon,
    required this.title,
    required this.items,
  });

  final IconData icon;
  final String title;
  final List<String> items;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 19, color: const Color(0xff0078d4)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 7),
                        child: SizedBox.square(
                          dimension: 4,
                          child: ColoredBox(color: Color(0xff737373)),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          item,
                          style: const TextStyle(
                            height: 1.45,
                            fontSize: 13,
                            color: Color(0xff4f4f4f),
                          ),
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

class _NavigationItem extends StatelessWidget {
  const _NavigationItem({
    required this.icon,
    required this.label,
    this.count,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final int? count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? const Color(0xffeff6ff) : Colors.transparent,
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            SizedBox(
              width: 3,
              height: 20,
              child: ColoredBox(
                color: selected ? const Color(0xff0078d4) : Colors.transparent,
              ),
            ),
            const SizedBox(width: 27),
            Icon(
              icon,
              size: 19,
              color: selected
                  ? const Color(0xff0078d4)
                  : const Color(0xff4b5563),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected
                      ? const Color(0xff0078d4)
                      : const Color(0xff4b5563),
                ),
              ),
            ),
            if (count != null && count! > 0)
              Padding(
                padding: const EdgeInsets.only(right: 14),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 12,
                    color: label == '较早前'
                        ? const Color(0xffb45353)
                        : selected
                        ? const Color(0xff0078d4)
                        : const Color(0xff6b7280),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _PageHeader extends StatelessWidget {
  const _PageHeader({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 26,
          fontWeight: FontWeight.w600,
          color: Color(0xff111827),
        ),
      ),
      if (subtitle.isNotEmpty) ...[
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: const TextStyle(fontSize: 13, color: Color(0xff666666)),
        ),
      ],
    ],
  );
}

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog({
    this.title = '软件更新',
    required this.message,
    required this.primaryLabel,
    required this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
  });

  final String title;
  final String message;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final hasSecondary = secondaryLabel != null && onSecondary != null;
    final primary = FilledButton(
      onPressed: onPrimary,
      style: FilledButton.styleFrom(
        minimumSize: Size(hasSecondary ? 0 : 76, 40),
        backgroundColor: const Color(0xff0078d4),
        foregroundColor: Colors.white,
        shape: const RoundedRectangleBorder(),
        textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      child: Text(primaryLabel),
    );
    return Dialog(
      child: SizedBox(
        width: 340,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xff111827),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: const TextStyle(
                  height: 1.5,
                  fontSize: 14,
                  color: Color(0xff4b5563),
                ),
              ),
              SizedBox(height: hasSecondary ? 24 : 20),
              if (hasSecondary)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: onSecondary,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(40),
                          foregroundColor: const Color(0xff4b5563),
                          side: const BorderSide(color: Color(0xffe5e7eb)),
                          shape: const RoundedRectangleBorder(),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        child: Text(secondaryLabel!),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: primary),
                  ],
                )
              else
                Align(alignment: Alignment.centerRight, child: primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _GitHubIcon extends StatelessWidget {
  const _GitHubIcon({this.size = 16, super.key});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _GitHubIconPainter());
}

class _GitHubIconPainter extends CustomPainter {
  const _GitHubIconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(5.99959, 14.6672)
      ..lineTo(5.99959, 12.0003)
      ..cubicTo(5.95292, 11.587, 5.98625, 11.1669, 6.09959, 10.7669)
      ..cubicTo(6.21293, 10.3669, 6.40628, 9.99349, 6.66629, 9.6668)
      ..cubicTo(4.66618, 9.6668, 2.66607, 8.33336, 2.66607, 5.99984)
      ..cubicTo(2.61171, 5.1683, 2.84733, 4.34363, 3.33277, 3.66632)
      ..cubicTo(3.13276, 2.89959, 3.13276, 2.09953, 3.33277, 1.3328)
      ..cubicTo(3.33277, 1.3328, 3.99948, 1.3328, 5.33288, 2.33288)
      ..cubicTo(7.09298, 1.99952, 8.90642, 1.99952, 10.6665, 2.33288)
      ..cubicTo(11.9999, 1.3328, 12.6666, 1.3328, 12.6666, 1.3328)
      ..cubicTo(12.8533, 2.09953, 12.8533, 2.89959, 12.6666, 3.66632)
      ..cubicTo(13.1533, 4.34637, 13.3867, 5.16644, 13.3333, 5.99984)
      ..cubicTo(13.3333, 8.33336, 11.3332, 9.6668, 9.33311, 9.6668)
      ..cubicTo(9.85309, 10.3269, 10.0926, 11.1651, 9.99981, 12.0003)
      ..lineTo(9.99981, 14.6672)
      ..moveTo(5.99959, 12.0003)
      ..cubicTo(2.99275, 13.3338, 2.66621, 10.6669, 1.3328, 10.6669);
    canvas.save();
    canvas.scale(size.width / 16, size.height / 16);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xff0078d4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.title,
    required this.subtitle,
    required this.control,
  });

  final String title;
  final String subtitle;
  final Widget control;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 72),
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xff111827),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12, color: Color(0xff666666)),
              ),
            ],
          ),
        ),
        const SizedBox(width: 24),
        control,
      ],
    ),
  );
}

enum TodoRecurrence { none, daily, weekly, monthly }

enum TodoDueAtSource { user, recurrence }

TodoEntry? nextRecurringTodo(
  TodoEntry todo,
  Iterable<TodoEntry> todos, [
  DateTime? completedAt,
]) {
  if (todo.recurrence == TodoRecurrence.none) {
    return null;
  }
  final nextId =
      todos.fold<int>(0, (maxId, item) => item.id > maxId ? item.id : maxId) +
      1;
  final completed = completedAt ?? todo.completedAt ?? DateTime.now();
  final nextDate = _nextRecurringDueDate(completed, todo.recurrence);
  final seriesId = todo.recurrenceSeriesId ?? todo.id.toString();
  final alreadyGenerated = todos.any(
    (item) =>
        item.id != todo.id &&
        item.recurrenceSeriesId == seriesId &&
        item.completedAt == null &&
        item.generatedByCompletion,
  );
  if (alreadyGenerated) return null;
  return TodoEntry(
    id: nextId,
    title: todo.title,
    createdAt: nextDate,
    recurrence: todo.recurrence,
    dueAt: _defaultTodoDueDate(nextDate, todo.recurrence),
    dueAtSource: TodoDueAtSource.recurrence,
    recurrenceSeriesId: seriesId,
    generatedFromTodoId: todo.id,
    generatedByCompletion: true,
    subtasks: todo.subtasks
        .map((subtask) => subtask.copyWith(isCompleted: false))
        .toList(),
  );
}

const _longOverdueRecurrenceThreshold = Duration(days: 365);

DateTime? nextRecurringEligibleAt(TodoEntry todo, DateTime completedAt) {
  if (todo.recurrence == TodoRecurrence.none) {
    return null;
  }
  final today = _startOfDay(completedAt);
  final dueAt = todo.dueAt ?? _defaultTodoDueDate(completedAt, todo.recurrence);
  if (completedAt.isAfter(dueAt) ||
      dueAt.isBefore(today.subtract(_longOverdueRecurrenceThreshold))) {
    return null;
  }
  return _nextRecurringDueDate(completedAt, todo.recurrence);
}

DateTime _nextRecurringDueDate(DateTime date, TodoRecurrence recurrence) =>
    switch (recurrence) {
      TodoRecurrence.daily => date.add(const Duration(days: 1)),
      TodoRecurrence.weekly => DateTime(
        date.year,
        date.month,
        date.day + (8 - date.weekday),
      ),
      TodoRecurrence.monthly => DateTime(date.year, date.month + 1, 1),
      TodoRecurrence.none => date,
    };

List<TodoEntry> materializeDueRecurringTodos(
  Iterable<TodoEntry> source,
  DateTime now,
) {
  final today = _startOfDay(now);
  final todos = List<TodoEntry>.of(source);
  var nextId =
      todos.fold<int>(
        0,
        (maximum, todo) => maximum > todo.id ? maximum : todo.id,
      ) +
      1;
  final seriesIdsWithOpenTodo = todos
      .where(
        (todo) => todo.completedAt == null && todo.recurrenceSeriesId != null,
      )
      .map((todo) => todo.recurrenceSeriesId!)
      .toSet();
  final latestBySeries = <String, TodoEntry>{};
  for (final todo in todos) {
    final seriesId = todo.recurrenceSeriesId;
    if (seriesId == null ||
        todo.completedAt == null ||
        todo.recurrenceNextEligibleAt == null) {
      continue;
    }
    final existing = latestBySeries[seriesId];
    if (existing == null || todo.completedAt!.isAfter(existing.completedAt!)) {
      latestBySeries[seriesId] = todo;
    }
  }
  for (final entry in latestBySeries.entries) {
    final template = entry.value;
    if (seriesIdsWithOpenTodo.contains(entry.key) ||
        template.recurrenceNextEligibleAt!.isAfter(today)) {
      continue;
    }
    todos.add(
      TodoEntry(
        id: nextId++,
        title: template.title,
        createdAt: today,
        dueAt: _defaultTodoDueDate(today, template.recurrence),
        dueAtSource: TodoDueAtSource.recurrence,
        recurrence: template.recurrence,
        recurrenceSeriesId: entry.key,
        generatedFromTodoId: template.id,
        generatedByCompletion: true,
        subtasks: template.subtasks
            .map((subtask) => subtask.copyWith(isCompleted: false))
            .toList(),
      ),
    );
    final generated = todos.last;
    final templateIndex = todos.indexWhere((todo) => todo.id == template.id);
    if (templateIndex >= 0) {
      todos[templateIndex] = todos[templateIndex].copyWith(
        generatedNextTodoId: generated.id,
      );
    }
  }
  return todos;
}

String todoRecurrenceLabel(TodoRecurrence value) => switch (value) {
  /*
  TodoRecurrence.none => '不循环',
  */
  TodoRecurrence.none => '不循环',
  TodoRecurrence.daily => '每天',
  TodoRecurrence.weekly => '每周',
  TodoRecurrence.monthly => '每月',
};

class TodoEntry {
  const TodoEntry({
    required this.id,
    required this.title,
    required this.createdAt,
    this.sortOrder,
    this.completedAt,
    this.recurrence = TodoRecurrence.none,
    this.subtasks = const [],
    this.dueAt,
    this.dueAtSource = TodoDueAtSource.user,
    this.recurrenceSeriesId,
    this.recurrenceNextEligibleAt,
    this.generatedFromTodoId,
    this.generatedNextTodoId,
    this.generatedByCompletion = false,
    this.nextTodoUserModified = false,
    this.reminderEnabled = false,
    this.reminderOffsetMinutes,
    this.remindedAt,
    this.reminderAt,
  });

  final int id;
  final String title;
  final DateTime createdAt;
  final DateTime? sortOrder;
  final DateTime? completedAt;
  final TodoRecurrence recurrence;
  final List<TodoSubtask> subtasks;
  final DateTime? dueAt;
  final TodoDueAtSource dueAtSource;
  final String? recurrenceSeriesId;
  final DateTime? recurrenceNextEligibleAt;
  final int? generatedFromTodoId;
  final int? generatedNextTodoId;
  final bool generatedByCompletion;
  final bool nextTodoUserModified;
  final bool reminderEnabled;
  final int? reminderOffsetMinutes;
  final DateTime? remindedAt;
  final DateTime? reminderAt;

  TodoEntry copyWith({
    String? title,
    DateTime? createdAt,
    DateTime? sortOrder,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    TodoRecurrence? recurrence,
    List<TodoSubtask>? subtasks,
    DateTime? dueAt,
    TodoDueAtSource? dueAtSource,
    bool clearDueAt = false,
    String? recurrenceSeriesId,
    DateTime? recurrenceNextEligibleAt,
    bool clearRecurrenceNextEligibleAt = false,
    int? generatedFromTodoId,
    int? generatedNextTodoId,
    bool? generatedByCompletion,
    bool? nextTodoUserModified,
    bool clearGeneratedNextTodoId = false,
    bool? reminderEnabled,
    int? reminderOffsetMinutes,
    DateTime? remindedAt,
    bool clearRemindedAt = false,
    DateTime? reminderAt,
  }) => TodoEntry(
    id: id,
    title: title ?? this.title,
    createdAt: createdAt ?? this.createdAt,
    sortOrder: sortOrder ?? this.sortOrder,
    completedAt: clearCompletedAt ? null : completedAt ?? this.completedAt,
    recurrence: recurrence ?? this.recurrence,
    subtasks: subtasks ?? this.subtasks,
    dueAt: clearDueAt ? null : dueAt ?? this.dueAt,
    dueAtSource: dueAtSource ?? this.dueAtSource,
    recurrenceSeriesId: recurrenceSeriesId ?? this.recurrenceSeriesId,
    recurrenceNextEligibleAt: clearRecurrenceNextEligibleAt
        ? null
        : recurrenceNextEligibleAt ?? this.recurrenceNextEligibleAt,
    generatedFromTodoId: generatedFromTodoId ?? this.generatedFromTodoId,
    generatedNextTodoId: clearGeneratedNextTodoId
        ? null
        : generatedNextTodoId ?? this.generatedNextTodoId,
    generatedByCompletion: generatedByCompletion ?? this.generatedByCompletion,
    nextTodoUserModified: nextTodoUserModified ?? this.nextTodoUserModified,
    reminderEnabled: reminderEnabled ?? this.reminderEnabled,
    reminderOffsetMinutes: reminderOffsetMinutes ?? this.reminderOffsetMinutes,
    remindedAt: clearRemindedAt ? null : remindedAt ?? this.remindedAt,
    reminderAt: reminderAt ?? this.reminderAt,
  );

  factory TodoEntry.fromJson(Map<String, dynamic> json) {
    final subtasks = json['subtasks'];
    if (subtasks is! List) {
      throw const FormatException('Todo field "subtasks" must be a list.');
    }
    return TodoEntry(
      id: _requiredInt(json, 'id'),
      title: _requiredString(json, 'title'),
      createdAt: _requiredDateTime(json, 'createdAt'),
      sortOrder: _optionalDateTime(json, 'sortOrder'),
      dueAt: _optionalDateTime(json, 'dueAt'),
      dueAtSource: TodoDueAtSource.values.firstWhere(
        (value) => value.name == _requiredString(json, 'dueAtSource'),
      ),
      completedAt: _optionalDateTime(json, 'completedAt'),
      recurrence: TodoRecurrence.values.firstWhere(
        (value) => value.name == _requiredString(json, 'recurrence'),
      ),
      subtasks: subtasks.map((item) {
        if (item is! Map) {
          throw const FormatException('Every subtask must be a JSON object.');
        }
        return TodoSubtask.fromJson(Map<String, dynamic>.from(item));
      }).toList(),
      recurrenceSeriesId: _optionalString(json, 'recurrenceSeriesId'),
      recurrenceNextEligibleAt: _optionalDateTime(
        json,
        'recurrenceNextEligibleAt',
      ),
      generatedFromTodoId: _optionalInt(json, 'generatedFromTodoId'),
      generatedNextTodoId: _optionalInt(json, 'generatedNextTodoId'),
      generatedByCompletion: _requiredBool(json, 'generatedByCompletion'),
      nextTodoUserModified: _requiredBool(json, 'nextTodoUserModified'),
      reminderEnabled: _requiredBool(json, 'reminderEnabled'),
      reminderOffsetMinutes: _optionalInt(json, 'reminderOffsetMinutes'),
      remindedAt: _optionalDateTime(json, 'remindedAt'),
      reminderAt: _optionalDateTime(json, 'reminderAt'),
    );
  }

  static int _requiredInt(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! int) {
      throw FormatException('Todo field "$key" must be an int.');
    }
    return value;
  }

  static int? _optionalInt(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is! int) {
      throw FormatException('Todo field "$key" must be an int.');
    }
    return value;
  }

  static String _requiredString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String) {
      throw FormatException('Todo field "$key" must be a string.');
    }
    return value;
  }

  static String? _optionalString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is! String) {
      throw FormatException('Todo field "$key" must be a string.');
    }
    return value;
  }

  static bool _requiredBool(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! bool) {
      throw FormatException('Todo field "$key" must be a bool.');
    }
    return value;
  }

  static DateTime _requiredDateTime(Map<String, dynamic> json, String key) =>
      _optionalDateTime(json, key) ??
      (throw FormatException('Todo field "$key" must be a date-time string.'));

  static DateTime? _optionalDateTime(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) return null;
    if (value is! String) {
      throw FormatException('Todo field "$key" must be a date-time string.');
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('Todo field "$key" is not a valid date-time.');
    }
    return parsed;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'createdAt': createdAt.toIso8601String(),
    'sortOrder': sortOrder?.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
    'recurrence': recurrence.name,
    'recurrenceNextEligibleAt': recurrenceNextEligibleAt?.toIso8601String(),
    'subtasks': subtasks.map((subtask) => subtask.toJson()).toList(),
    'dueAt': dueAt?.toIso8601String(),
    'dueAtSource': dueAtSource.name,
    'recurrenceSeriesId': recurrenceSeriesId,
    'generatedFromTodoId': generatedFromTodoId,
    'generatedNextTodoId': generatedNextTodoId,
    'generatedByCompletion': generatedByCompletion,
    'nextTodoUserModified': nextTodoUserModified,
    'reminderEnabled': reminderEnabled,
    'reminderOffsetMinutes': reminderOffsetMinutes,
    'remindedAt': remindedAt?.toIso8601String(),
    'reminderAt': reminderAt?.toIso8601String(),
  };
}

class TodoSubtask {
  const TodoSubtask({
    required this.id,
    required this.title,
    this.isCompleted = false,
  });

  factory TodoSubtask.create() => TodoSubtask(
    id: DateTime.now().microsecondsSinceEpoch.toString(),
    title: '',
  );

  factory TodoSubtask.fromTodo(TodoEntry todo) => TodoSubtask(
    id: 'todo-${todo.id}',
    title: todo.title,
    isCompleted: todo.completedAt != null,
  );

  factory TodoSubtask.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final title = json['title'];
    final isCompleted = json['isCompleted'];
    if (id is! String || title is! String || isCompleted is! bool) {
      throw const FormatException('Subtask data has invalid fields.');
    }
    return TodoSubtask(id: id, title: title, isCompleted: isCompleted);
  }

  final String id;
  final String title;
  final bool isCompleted;

  TodoSubtask copyWith({String? title, bool? isCompleted}) => TodoSubtask(
    id: id,
    title: title ?? this.title,
    isCompleted: isCompleted ?? this.isCompleted,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'isCompleted': isCompleted,
  };
}

/// Applies one hierarchy drag operation to a todo list.
///
/// The list is mutated only after all ids and target constraints have been
/// validated, so both the settings panel and bubble window share the same
/// no-duplicate/no-self-drop behavior.
bool moveTodoSubtask(
  List<TodoEntry> todos,
  TodoSubtaskDragData drag, {
  required int targetParentId,
  String? targetSubtaskId,
  bool after = false,
}) {
  final sourceIndex = todos.indexWhere((todo) => todo.id == drag.parentId);
  final targetIndex = todos.indexWhere((todo) => todo.id == targetParentId);
  if (sourceIndex < 0 || targetIndex < 0) return false;
  if (targetSubtaskId == drag.subtaskId) return false;
  final source = todos[sourceIndex];
  final target = todos[targetIndex];
  if (target.completedAt != null) return false;
  final subtaskIndex = source.subtasks.indexWhere(
    (subtask) => subtask.id == drag.subtaskId,
  );
  if (subtaskIndex < 0) return false;

  final subtask = source.subtasks[subtaskIndex];
  // Subtask ids are globally unique in normal data. If legacy data already
  // contains the same id in the destination, reject the move so the source
  // item is never silently replaced or appears to disappear.
  if (sourceIndex != targetIndex &&
      target.subtasks.any((item) => item.id == subtask.id)) {
    return false;
  }
  final sourceSubtasks = List<TodoSubtask>.of(source.subtasks)
    ..removeAt(subtaskIndex);
  final targetSubtasks = sourceIndex == targetIndex
      ? sourceSubtasks
      : List<TodoSubtask>.of(target.subtasks);
  var insertionIndex = targetSubtasks.length;
  if (targetSubtaskId != null) {
    final targetSubtaskIndex = targetSubtasks.indexWhere(
      (item) => item.id == targetSubtaskId,
    );
    if (targetSubtaskIndex < 0) return false;
    insertionIndex = targetSubtaskIndex + (after ? 1 : 0);
  }
  targetSubtasks.insert(insertionIndex, subtask);

  final sourceUpdated = source.copyWith(
    subtasks: sourceIndex == targetIndex ? targetSubtasks : sourceSubtasks,
    nextTodoUserModified: source.generatedFromTodoId != null
        ? true
        : source.nextTodoUserModified,
  );
  if (sourceIndex == targetIndex) {
    todos[sourceIndex] = sourceUpdated;
  } else {
    todos[sourceIndex] = sourceUpdated;
    todos[targetIndex] = target.copyWith(
      subtasks: targetSubtasks,
      nextTodoUserModified: target.generatedFromTodoId != null
          ? true
          : target.nextTodoUserModified,
    );
  }
  return true;
}

TodoEntry todoFromSubtask(TodoEntry parent, TodoSubtask subtask, int id) =>
    TodoEntry(
      id: id,
      title: subtask.title.trim(),
      createdAt: parent.createdAt,
      sortOrder: parent.sortOrder,
      completedAt: subtask.isCompleted ? DateTime.now() : null,
      recurrence: parent.recurrence,
      subtasks: const [],
      dueAt: parent.dueAt,
      recurrenceSeriesId: parent.recurrenceSeriesId,
      recurrenceNextEligibleAt: parent.recurrenceNextEligibleAt,
      generatedFromTodoId: parent.generatedFromTodoId,
      generatedNextTodoId: parent.generatedNextTodoId,
      generatedByCompletion: parent.generatedByCompletion,
      nextTodoUserModified:
          parent.nextTodoUserModified || parent.generatedFromTodoId != null,
      reminderEnabled: parent.reminderEnabled,
      reminderOffsetMinutes: parent.reminderOffsetMinutes,
      remindedAt: parent.remindedAt,
      reminderAt: parent.reminderAt,
    );

bool promoteTodoSubtask(
  List<TodoEntry> todos,
  TodoSubtaskDragData drag, {
  required int targetTodoId,
  required bool after,
  required int newTodoId,
  bool allowSameParent = false,
}) {
  final sourceIndex = todos.indexWhere((todo) => todo.id == drag.parentId);
  final targetIndex = todos.indexWhere((todo) => todo.id == targetTodoId);
  if (sourceIndex < 0 ||
      targetIndex < 0 ||
      (!allowSameParent && sourceIndex == targetIndex)) {
    return false;
  }
  final source = todos[sourceIndex];
  final subtask = source.subtasks.cast<TodoSubtask?>().firstWhere(
    (item) => item!.id == drag.subtaskId,
    orElse: () => null,
  );
  if (subtask == null || subtask.title.trim().isEmpty) return false;
  final sourceWithoutSubtask = source.copyWith(
    subtasks: source.subtasks.where((item) => item.id != subtask.id).toList(),
    nextTodoUserModified: source.generatedFromTodoId != null
        ? true
        : source.nextTodoUserModified,
  );
  if (sourceIndex == targetIndex) {
    // A child can be dropped immediately before or after its own parent to
    // become a top-level item. Remove the child first, then insert the new
    // item relative to the parent's original position.
    todos[sourceIndex] = sourceWithoutSubtask;
    todos.insert(
      sourceIndex + (after ? 1 : 0),
      todoFromSubtask(source, subtask, newTodoId),
    );
    return true;
  }
  todos[sourceIndex] = sourceWithoutSubtask;
  todos.insert(
    targetIndex + (after ? 1 : 0),
    todoFromSubtask(source, subtask, newTodoId),
  );
  return true;
}

bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime todoSortAt(TodoEntry todo) => todo.sortOrder ?? todo.createdAt;

bool _todayTodosAreCompleted(Iterable<TodoEntry> todos, [DateTime? now]) {
  final today = now ?? DateTime.now();
  final todayTodos = todayPanelTodos(todos, today);
  return todayTodos.isNotEmpty &&
      todayTodos.every((todo) => todo.completedAt != null);
}

bool _allTodosAreCompleted(Iterable<TodoEntry> todos) {
  final remainingTodos = todos.toList(growable: false);
  return remainingTodos.isNotEmpty &&
      remainingTodos.every((todo) => todo.completedAt != null);
}

Duration _timeUntilNextMidnight(DateTime now) {
  final nextMidnight = DateTime(now.year, now.month, now.day + 1);
  return nextMidnight.difference(now);
}

DateTime _startOfDay(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime _endOfDay(DateTime value) =>
    DateTime(value.year, value.month, value.day, 23, 59, 59, 999);

DateTime _defaultTodoDueDate(DateTime value, TodoRecurrence recurrence) =>
    switch (recurrence) {
      TodoRecurrence.weekly => _endOfDay(
        DateTime(value.year, value.month, value.day + (7 - value.weekday)),
      ),
      TodoRecurrence.monthly => _endOfDay(
        DateTime(value.year, value.month + 1, 0),
      ),
      TodoRecurrence.none || TodoRecurrence.daily => _endOfDay(value),
    };

List<TodoEntry> todayPanelTodos(Iterable<TodoEntry> todos, DateTime today) {
  final start = _startOfDay(today);
  return todos
      .where(
        (todo) =>
            (todo.completedAt == null &&
                (todo.dueAt == null || !todo.dueAt!.isBefore(start))) ||
            (todo.completedAt != null && _isSameDay(todo.completedAt!, today)),
      )
      .toList(growable: false);
}

List<TodoEntry> earlierTodos(Iterable<TodoEntry> todos, DateTime today) => todos
    .where(
      (todo) =>
          todo.completedAt == null &&
          todo.dueAt != null &&
          todo.dueAt!.isBefore(_startOfDay(today)),
    )
    .toList(growable: false);

List<TodoEntry> plannedTodos(Iterable<TodoEntry> todos, DateTime today) => todos
    .where(
      (todo) =>
          todo.completedAt == null &&
          todo.dueAt != null &&
          todo.dueAt!.isAfter(_endOfDay(today)),
    )
    .toList(growable: false);

List<TodoEntry> visibleBubbleTodos(Iterable<TodoEntry> todos, DateTime today) {
  final cutoff = _startOfDay(today).subtract(const Duration(days: 7));
  final visible = todos
      .where(
        (todo) =>
            (todo.completedAt == null &&
                (todo.dueAt == null ||
                    _isSameDay(todo.dueAt!, today) ||
                    (todo.dueAt!.isBefore(_startOfDay(today)) &&
                        todo.dueAt!.isAfter(cutoff)))) ||
            (todo.completedAt != null && _isSameDay(todo.completedAt!, today)),
      )
      .toList();
  visible.sort((a, b) => compareBubbleTodos(a, b, today));
  return visible;
}

int compareBubbleTodos(TodoEntry a, TodoEntry b, DateTime today) {
  return todoSortAt(a).compareTo(todoSortAt(b));
}

List<TodoEntry> completeTodoAndGenerateNext(
  List<TodoEntry> todos,
  int todoId,
  DateTime completedAt,
) {
  final index = todos.indexWhere((item) => item.id == todoId);
  if (index < 0) return todos;
  final todo = todos[index];
  if (todo.completedAt != null) return todos;
  todos[index] = todo.copyWith(
    completedAt: completedAt,
    recurrenceSeriesId: todo.recurrence == TodoRecurrence.none
        ? null
        : todo.recurrenceSeriesId ?? todo.id.toString(),
    recurrenceNextEligibleAt: nextRecurringEligibleAt(todo, completedAt),
    remindedAt: completedAt,
  );
  if (todo.recurrence != TodoRecurrence.none) {
    final next = nextRecurringTodo(todos[index], todos, completedAt);
    if (next != null) {
      todos.add(next);
      todos[index] = todos[index].copyWith(generatedNextTodoId: next.id);
    }
  }
  return todos;
}

List<TodoEntry> restoreTodoAndRemoveGeneratedNext(
  List<TodoEntry> todos,
  int todoId,
) {
  final index = todos.indexWhere((item) => item.id == todoId);
  if (index < 0) return todos;
  final todo = todos[index];
  final generatedId = todo.generatedNextTodoId;
  todos[index] = todo.copyWith(
    clearCompletedAt: true,
    clearRecurrenceNextEligibleAt: true,
    clearGeneratedNextTodoId: true,
    clearRemindedAt:
        todo.reminderAt != null && todo.reminderAt!.isAfter(DateTime.now()),
  );
  if (generatedId != null) {
    todos.removeWhere(
      (item) =>
          item.id == generatedId &&
          item.generatedFromTodoId == todo.id &&
          item.recurrenceSeriesId == todo.recurrenceSeriesId &&
          item.generatedByCompletion,
    );
  }
  return todos;
}

DateTime reminderTimeFor(TodoEntry todo) {
  final dueAt = _startOfDay(todo.dueAt ?? todo.createdAt);
  return dueAt
      .add(const Duration(hours: 9))
      .subtract(Duration(minutes: todo.reminderOffsetMinutes ?? 0));
}

bool shouldShowReminder(TodoEntry todo, DateTime now) =>
    todo.completedAt == null &&
    todo.reminderEnabled &&
    todo.remindedAt == null &&
    now.isAfter(todo.reminderAt ?? reminderTimeFor(todo));

String _formatTodoDate(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  return '${value.year}/$month/$day';
}

String _formatTodoDateTime(DateTime value) =>
    '${_formatTodoDate(value)} ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

class _TodoEmptyState extends StatelessWidget {
  const _TodoEmptyState(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 4),
    child: Text(
      message,
      style: const TextStyle(color: Color(0xff666666), fontSize: 13),
    ),
  );
}

class _DeleteTodoDialog extends StatelessWidget {
  const _DeleteTodoDialog({
    required this.title,
    required this.onCancelled,
    required this.onConfirmed,
    this.confirmKey,
    this.accentColor = const Color(0xffffb6c1),
  });

  final String title;
  final Key? confirmKey;
  final Color accentColor;
  final VoidCallback onCancelled;
  final VoidCallback onConfirmed;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: Colors.white,
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 40),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(12)),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '删除 Todo',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xff4a4a4a),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              /*
              '确定要删除“$title”吗？',
              */
              '确定要删除“$title”吗？',
              style: const TextStyle(
                fontSize: 13,
                height: 1.4,
                color: Color(0xff4a4a4a),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onCancelled,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accentColor,
                      minimumSize: const Size.fromHeight(40),
                      side: BorderSide(color: accentColor, width: 1),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(8)),
                      ),
                      textStyle: const TextStyle(fontSize: 13),
                    ),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: confirmKey,
                    onPressed: onConfirmed,
                    style: FilledButton.styleFrom(
                      backgroundColor: accentColor,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(40),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(8)),
                      ),
                      textStyle: const TextStyle(fontSize: 13),
                    ),
                    child: const Text('删除'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _TodoCheckControl extends StatelessWidget {
  const _TodoCheckControl({
    required this.value,
    required this.onChanged,
    this.dimension = 18,
    super.key,
  });

  final bool value;
  final VoidCallback? onChanged;
  final double dimension;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: value,
    enabled: onChanged != null,
    child: GestureDetector(
      onTap: onChanged,
      child: SizedBox.square(
        dimension: dimension,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: value ? const Color(0xff0078d4) : Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: value ? const Color(0xff0078d4) : const Color(0xffd1d5db),
            ),
          ),
          child: value
              ? Icon(
                  Icons.check_rounded,
                  size: dimension * 5 / 9,
                  color: Colors.white,
                )
              : null,
        ),
      ),
    ),
  );
}

class _TodoInputIconButton extends StatelessWidget {
  const _TodoInputIconButton({
    required this.tooltip,
    required this.onPressed,
    required this.icon,
    super.key,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final IconData icon;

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
    child: SizedBox.square(
      dimension: 22,
      child: IconButton(
        tooltip: '',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 22, height: 22),
        style: const ButtonStyle(
          overlayColor: WidgetStatePropertyAll(Colors.transparent),
        ),
        onPressed: onPressed,
        icon: Icon(icon, size: 17, color: const Color(0xff9ca3af)),
      ),
    ),
  );
}

class _TodoInputMenuButton<T> extends StatelessWidget {
  const _TodoInputMenuButton({
    required this.tooltip,
    required this.onSelected,
    required this.itemBuilder,
    required this.icon,
    super.key,
  });

  final String tooltip;
  final ValueChanged<T> onSelected;
  final PopupMenuItemBuilder<T> itemBuilder;
  final IconData icon;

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
        const TextSpan(text: '\n\n设置任务提醒时间'),
      ],
    ),
    child: SizedBox.square(
      dimension: 22,
      child: PopupMenuButton<T>(
        tooltip: '',
        padding: const EdgeInsets.all(3),
        style: const ButtonStyle(
          overlayColor: WidgetStatePropertyAll(Colors.transparent),
          backgroundColor: WidgetStatePropertyAll(Colors.transparent),
          shadowColor: WidgetStatePropertyAll(Colors.transparent),
        ),
        onSelected: onSelected,
        itemBuilder: itemBuilder,
        child: Icon(icon, size: 17, color: const Color(0xff9ca3af)),
      ),
    ),
  );
}

class _RecurrenceInputButton extends StatelessWidget {
  const _RecurrenceInputButton({
    required this.visible,
    required this.value,
    required this.onChanged,
    this.bubbleStyle = false,
    super.key,
  });
  final bool visible;
  final TodoRecurrence value;
  final ValueChanged<TodoRecurrence> onChanged;
  final bool bubbleStyle;

  @override
  Widget build(BuildContext context) => visible
      ? Tooltip(
          richMessage: const TextSpan(
            style: TextStyle(
              color: Color(0xff4a4a4a),
              fontSize: 12,
              height: 1.0,
            ),
            children: [
              TextSpan(
                text: '重复',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              TextSpan(text: '\n\n设置任务重复周期'),
            ],
          ),
          preferBelow: false,
          decoration: bubbleStyle
              ? BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: const Color(0xfffde8ed), width: 1),
                  borderRadius: BorderRadius.circular(6),
                )
              : null,
          padding: bubbleStyle
              ? const EdgeInsets.symmetric(horizontal: 10, vertical: 8)
              : null,
          child: SizedBox.square(
            dimension: 22,
            child: PopupMenuButton<TodoRecurrence>(
              tooltip: '',
              splashRadius: 0,
              enableFeedback: false,
              style: ButtonStyle(
                overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                backgroundColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                shadowColor: const WidgetStatePropertyAll(Colors.transparent),
              ),
              onSelected: onChanged,
              itemBuilder: (_) => TodoRecurrence.values
                  .where((item) => item != TodoRecurrence.none)
                  .map(
                    (item) => PopupMenuItem(
                      value: item,
                      height: 34,
                      child: Text(
                        todoRecurrenceLabel(item),
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xff4a4a4a),
                        ),
                      ),
                    ),
                  )
                  .toList(),
              color: bubbleStyle ? const Color(0xfffffbfc) : Colors.white,
              elevation: bubbleStyle ? 0 : 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(bubbleStyle ? 6 : 3),
                side: bubbleStyle
                    ? const BorderSide(color: Color(0xfffde8ed))
                    : BorderSide.none,
              ),
              constraints: const BoxConstraints(minWidth: 120),
              padding: const EdgeInsets.all(3),
              child: SizedBox(
                width: 16,
                height: 16,
                child: Icon(
                  LucideIcons.repeat300,
                  color: bubbleStyle
                      ? const Color(0xffffb6c1)
                      : const Color(0xff9ca3af),
                  size: 17,
                ),
              ),
            ),
          ),
        )
      : const SizedBox(width: 0, height: 0);
}

class _PanelData {
  const _PanelData({
    required this.todos,
    required this.launchAtStartup,
    required this.exitTrayOnPetExit,
    required this.skipTodoDeleteConfirmation,
    required this.bubbleVisibleByDefault,
    required this.autoUpdate,
  });

  const _PanelData.defaults()
    : todos = const [],
      launchAtStartup = false,
      exitTrayOnPetExit = true,
      skipTodoDeleteConfirmation = false,
      bubbleVisibleByDefault = true,
      autoUpdate = false;

  final List<TodoEntry> todos;
  final bool launchAtStartup;
  final bool exitTrayOnPetExit;
  final bool skipTodoDeleteConfirmation;
  final bool bubbleVisibleByDefault;
  final bool autoUpdate;

  _PanelData copyWith({
    List<TodoEntry>? todos,
    bool? launchAtStartup,
    bool? exitTrayOnPetExit,
    bool? skipTodoDeleteConfirmation,
    bool? bubbleVisibleByDefault,
    bool? autoUpdate,
  }) => _PanelData(
    todos: todos ?? this.todos,
    launchAtStartup: launchAtStartup ?? this.launchAtStartup,
    exitTrayOnPetExit: exitTrayOnPetExit ?? this.exitTrayOnPetExit,
    skipTodoDeleteConfirmation:
        skipTodoDeleteConfirmation ?? this.skipTodoDeleteConfirmation,
    bubbleVisibleByDefault:
        bubbleVisibleByDefault ?? this.bubbleVisibleByDefault,
    autoUpdate: autoUpdate ?? this.autoUpdate,
  );
}

Future<DateTime?> showPanelDateTimePicker({
  required BuildContext context,
  required DateTime initialDateTime,
  required DateTime firstDate,
  required DateTime lastDate,
  required bool showTime,
  Offset? anchor,
}) => showGeneralDialog<DateTime>(
  context: context,
  barrierDismissible: true,
  barrierLabel: '关闭日期选择器',
  barrierColor: Colors.transparent,
  transitionDuration: const Duration(milliseconds: 120),
  pageBuilder: (context, _, _) {
    const width = 392.0;
    const height = 489.0;
    final screen = MediaQuery.sizeOf(context);
    final position = anchor ?? screen.center(Offset.zero);
    final left = (position.dx + 12).clamp(12.0, screen.width - width - 12);
    final top = (position.dy + 12).clamp(12.0, screen.height - height - 12);
    return Stack(
      children: [
        Positioned(
          left: left,
          top: top,
          width: width,
          child: _PanelDateTimePicker(
            initialDateTime: initialDateTime,
            firstDate: firstDate,
            lastDate: lastDate,
            showTime: showTime,
          ),
        ),
      ],
    );
  },
  transitionBuilder: (_, animation, _, child) =>
      FadeTransition(opacity: animation, child: child),
);

class _PanelDateTimePicker extends StatefulWidget {
  const _PanelDateTimePicker({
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
  State<_PanelDateTimePicker> createState() => _PanelDateTimePickerState();
}

class _PanelDateTimePickerState extends State<_PanelDateTimePicker> {
  static const _footerControlHeight = 40.0;

  late DateTime _selectedDate;
  late DateTime _visibleMonth;
  late TextEditingController _dateController;
  late TextEditingController _timeController;

  @override
  void initState() {
    super.initState();
    _selectedDate = _dateOnly(widget.initialDateTime);
    _visibleMonth = DateTime(_selectedDate.year, _selectedDate.month);
    _dateController = TextEditingController(text: _formatDate(_selectedDate));
    _timeController = TextEditingController(
      text: _formatTime(
        widget.initialDateTime.hour,
        widget.initialDateTime.minute,
      ),
    );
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

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 12,
    shadowColor: const Color(0x38000000),
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(8)),
      side: BorderSide(color: Color(0xffe5e7eb)),
    ),
    child: SizedBox(
      key: const ValueKey('panel-date-time-picker'),
      width: 392,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(height: 332, child: _buildCalendar()),
          const Divider(height: 1, thickness: 1, color: Color(0xffe5e7eb)),
          _buildFooter(),
        ],
      ),
    ),
  );

  Widget _buildCalendar() => Column(
    children: [
      Container(
        height: 44,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: Alignment.centerLeft,
        decoration: const BoxDecoration(
          color: Color(0xfff9fafb),
          border: Border(bottom: BorderSide(color: Color(0xffe5e7eb))),
        ),
        child: Text(
          widget.showTime ? '选择日期和时间' : '选择日期',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: Color(0xff4b5563),
          ),
        ),
      ),
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Column(
            children: [
              _buildMonthNavigator(),
              const SizedBox(height: 4),
              _buildWeekdayHeader(),
              const SizedBox(height: 4),
              Expanded(child: _buildCalendarGrid()),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _buildMonthNavigator() => SizedBox(
    height: 32,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Tooltip(
          message: '上个月',
          child: IconButton(
            onPressed: () => _changeMonth(-1),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            icon: const Icon(
              LucideIcons.chevronLeft300,
              size: 18,
              color: Color(0xff4b5563),
            ),
          ),
        ),
        Text(
          '${_visibleMonth.year}年${_visibleMonth.month}月',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Color(0xff111827),
          ),
        ),
        Tooltip(
          message: '下个月',
          child: IconButton(
            onPressed: () => _changeMonth(1),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            icon: const Icon(
              LucideIcons.chevronRight300,
              size: 18,
              color: Color(0xff4b5563),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildWeekdayHeader() => SizedBox(
    height: 24,
    child: Row(
      children: [
        for (final day in const ['日', '一', '二', '三', '四', '五', '六'])
          Expanded(
            child: Center(
              child: Text(
                day,
                style: const TextStyle(fontSize: 13, color: Color(0xff737b86)),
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
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: week == 5 ? 0 : 2),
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
                        key: ValueKey('panel-date-cell-${_formatDate(date)}'),
                        onPressed: available ? () => _selectDate(date) : null,
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(32, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          backgroundColor: selected
                              ? const Color(0xff0078d4)
                              : Colors.transparent,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          '${date.day}',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: selected
                                ? FontWeight.bold
                                : FontWeight.w500,
                            color: selected
                                ? Colors.white
                                : !available || !inMonth
                                ? const Color(0xff9ca3af)
                                : const Color(0xff111827),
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

  Widget _buildFooter() => Theme(
    data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                flex: 3,
                child: _buildInputGroup(
                  const ValueKey('panel-date-input'),
                  '日期',
                  _dateController,
                  _onDateChanged,
                  'YYYY-MM-DD',
                ),
              ),
              if (widget.showTime) ...[
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: _buildInputGroup(
                    const ValueKey('panel-time-input'),
                    '时间',
                    _timeController,
                    (_) => setState(() {}),
                    'HH:MM',
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                key: const ValueKey('panel-date-time-cancel-button'),
                style: OutlinedButton.styleFrom(
                  fixedSize: const Size(96, _footerControlHeight),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xff0078d4),
                  side: const BorderSide(color: Color(0xff0078d4), width: 1),
                  padding: EdgeInsets.zero,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(6)),
                  ),
                ),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(
                  '取消',
                  style: TextStyle(
                    fontFamily: _controlPanelFontFamily,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const ValueKey('panel-date-time-confirm-button'),
                style: FilledButton.styleFrom(
                  fixedSize: const Size(96, _footerControlHeight),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  backgroundColor: const Color(0xff0078d4),
                  disabledBackgroundColor: const Color(0xffbfdbf7),
                  side: const BorderSide(color: Color(0xff0078d4), width: 1),
                  padding: EdgeInsets.zero,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(Radius.circular(6)),
                  ),
                ),
                onPressed: _canConfirm
                    ? () {
                        final date = _inputDate!;
                        final time = widget.showTime
                            ? _inputTime!
                            : (
                                hour: widget.initialDateTime.hour,
                                minute: widget.initialDateTime.minute,
                              );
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
                  style: TextStyle(
                    fontFamily: _controlPanelFontFamily,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _buildInputGroup(
    Key inputKey,
    String label,
    TextEditingController controller,
    ValueChanged<String> onChanged,
    String hint,
  ) => SizedBox(
    height: 68,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 20,
          child: Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Text(
              label,
              style: const TextStyle(fontSize: 14, color: Color(0xff4b5563)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: _footerControlHeight,
          child: TextField(
            key: inputKey,
            controller: controller,
            cursorWidth: _panelCursorWidth,
            onChanged: onChanged,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9:-]')),
            ],
            style: const TextStyle(fontSize: 14, color: Color(0xff111827)),
            decoration: InputDecoration(
              hintText: hint,
              isDense: false,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              border: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(4)),
                borderSide: BorderSide(color: Color(0xffd1d5db), width: 1),
              ),
              enabledBorder: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(4)),
                borderSide: BorderSide(color: Color(0xffd1d5db), width: 1),
              ),
              focusedBorder: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(4)),
                borderSide: BorderSide(color: Color(0xff0078d4), width: 1),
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

class _PanelDataStore {
  static File get _file {
    final localAppData = Platform.environment['LOCALAPPDATA'];
    final base = localAppData == null || localAppData.isEmpty
        ? Directory.systemTemp.path
        : localAppData;
    return File('$base\\Remielle\\control_panel.json');
  }

  static File get _lockFile => File('${_file.path}.lock');
  static File get _temporaryFile => File('${_file.path}.tmp');

  static Future<_PanelData> load() async {
    if (_isFlutterTest) return const _PanelData.defaults();
    return _withLock(() async {
      final data = await _readUnlocked();
      final today = _startOfDay(DateTime.now());
      final todos = materializeDueRecurringTodos(data.todos, today);
      if (todos.length == data.todos.length) return data;
      final scheduled = data.copyWith(todos: List.unmodifiable(todos));
      await _writeUnlocked(scheduled);
      return scheduled;
    });
  }

  static Future<_PanelData> mergeAndSave({
    required _PanelData base,
    required _PanelData desired,
  }) async {
    if (_isFlutterTest) return desired;
    return _withLock(() async {
      final latest = await _readUnlocked();
      final merged = _merge(base: base, desired: desired, latest: latest);
      await _writeUnlocked(merged);
      return merged;
    });
  }

  static Future<_PanelData> update(
    _PanelData Function(_PanelData current) change,
  ) async {
    if (_isFlutterTest) return change(const _PanelData.defaults());
    return _withLock(() async {
      final updated = change(await _readUnlocked());
      await _writeUnlocked(updated);
      return updated;
    });
  }

  static Future<T> _withLock<T>(Future<T> Function() action) async {
    await _lockFile.parent.create(recursive: true);
    final lock = await _lockFile.open(mode: FileMode.append);
    await lock.lock(FileLock.blockingExclusive);
    try {
      return await action();
    } finally {
      await lock.unlock();
      await lock.close();
    }
  }

  static Future<_PanelData> _readUnlocked() async {
    if (!await _file.exists()) return const _PanelData.defaults();
    var decoded = jsonDecode(await _file.readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Todo data must be a JSON object.');
    }
    if (_isLegacyData(decoded)) {
      decoded = await _migrateLegacyData(decoded);
    }
    final todosJson = decoded['todos'];
    if (todosJson is! List) {
      throw const FormatException('Todo data field "todos" must be a list.');
    }
    return _PanelData(
      todos: List.unmodifiable(
        todosJson.map((item) {
          if (item is! Map) {
            throw const FormatException('Every todo must be a JSON object.');
          }
          return TodoEntry.fromJson(Map<String, dynamic>.from(item));
        }),
      ),
      launchAtStartup: _requiredBool(decoded, 'launchAtStartup'),
      exitTrayOnPetExit: _requiredBool(decoded, 'exitTrayOnPetExit'),
      skipTodoDeleteConfirmation: _requiredBool(
        decoded,
        'skipTodoDeleteConfirmation',
      ),
      bubbleVisibleByDefault: _requiredBool(decoded, 'bubbleVisibleByDefault'),
      autoUpdate: _requiredBool(decoded, 'autoUpdate'),
    );
  }

  static bool _isLegacyData(Map<String, dynamic> data) {
    final todos = data['todos'];
    return data['bubbleVisibleByDefault'] is! bool ||
        data['autoUpdate'] is! bool ||
        todos is List &&
            todos.any(
              (item) =>
                  item is Map &&
                  (item['subtasks'] is! List ||
                      item['recurrence'] is! String ||
                      item['dueAtSource'] is! String),
            );
  }

  static Future<Map<String, dynamic>> _migrateLegacyData(
    Map<String, dynamic> source,
  ) async {
    final backup = File('${_file.path}.bak-v1.1.0');
    if (!await backup.exists()) {
      await _file.copy(backup.path);
    }
    final todos = source['todos'];
    if (todos is! List) {
      throw const FormatException('Todo data field "todos" must be a list.');
    }
    final migratedTodos = todos.map((item) {
      if (item is! Map) {
        throw const FormatException('Every todo must be a JSON object.');
      }
      final todo = Map<String, dynamic>.from(item);
      todo['recurrence'] ??= TodoRecurrence.none.name;
      todo['subtasks'] ??= <dynamic>[];
      todo['dueAtSource'] ??= TodoDueAtSource.user.name;
      todo['generatedByCompletion'] ??= false;
      todo['nextTodoUserModified'] ??= false;
      todo['reminderEnabled'] ??= false;
      return todo;
    }).toList();
    final migrated = Map<String, dynamic>.from(source)
      ..['todos'] = migratedTodos
      ..['launchAtStartup'] = source['launchAtStartup'] is bool
          ? source['launchAtStartup']
          : false
      ..['exitTrayOnPetExit'] = source['exitTrayOnPetExit'] is bool
          ? source['exitTrayOnPetExit']
          : source['exitTrayOnClose'] is bool
          ? source['exitTrayOnClose']
          : true
      ..['skipTodoDeleteConfirmation'] =
          source['skipTodoDeleteConfirmation'] is bool
          ? source['skipTodoDeleteConfirmation']
          : false
      ..['bubbleVisibleByDefault'] = source['bubbleVisibleByDefault'] is bool
          ? source['bubbleVisibleByDefault']
          : true
      ..['autoUpdate'] = source['autoUpdate'] is bool
          ? source['autoUpdate']
          : false;
    for (final todo in migratedTodos) {
      TodoEntry.fromJson(todo);
    }
    await _temporaryFile.writeAsString(jsonEncode(migrated), flush: true);
    await _temporaryFile.rename(_file.path);
    return migrated;
  }

  static bool _requiredBool(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! bool) {
      throw FormatException('Todo data field "$key" must be a bool.');
    }
    return value;
  }

  static Future<void> _writeUnlocked(_PanelData data) async {
    await _file.parent.create(recursive: true);
    await _temporaryFile.writeAsString(
      jsonEncode({
        'todos': data.todos.map((todo) => todo.toJson()).toList(),
        'launchAtStartup': data.launchAtStartup,
        'exitTrayOnPetExit': data.exitTrayOnPetExit,
        'skipTodoDeleteConfirmation': data.skipTodoDeleteConfirmation,
        'bubbleVisibleByDefault': data.bubbleVisibleByDefault,
        'autoUpdate': data.autoUpdate,
      }),
      flush: true,
    );
    await _temporaryFile.rename(_file.path);
  }

  static _PanelData _merge({
    required _PanelData base,
    required _PanelData desired,
    required _PanelData latest,
  }) {
    final desiredById = {for (final todo in desired.todos) todo.id: todo};
    final baseById = {for (final todo in base.todos) todo.id: todo};
    final latestTodos = List<TodoEntry>.of(latest.todos);

    for (final entry in baseById.entries) {
      final desiredTodo = desiredById[entry.key];
      final latestIndex = latestTodos.indexWhere(
        (todo) => todo.id == entry.key,
      );
      if (desiredTodo == null) {
        if (latestIndex >= 0) latestTodos.removeAt(latestIndex);
        continue;
      }
      if (_sameTodo(entry.value, desiredTodo)) continue;
      if (latestIndex < 0) {
        throw StateError('Todo ${entry.key} was removed by another window.');
      }
      latestTodos[latestIndex] = desiredTodo;
    }

    for (final todo in desired.todos) {
      if (baseById.containsKey(todo.id)) continue;
      if (latestTodos.any((item) => item.id == todo.id)) {
        throw StateError('Todo id ${todo.id} already exists.');
      }
      latestTodos.add(todo);
    }

    return latest.copyWith(
      todos: List.unmodifiable(latestTodos),
      launchAtStartup: desired.launchAtStartup != base.launchAtStartup
          ? desired.launchAtStartup
          : latest.launchAtStartup,
      exitTrayOnPetExit: desired.exitTrayOnPetExit != base.exitTrayOnPetExit
          ? desired.exitTrayOnPetExit
          : latest.exitTrayOnPetExit,
      skipTodoDeleteConfirmation:
          desired.skipTodoDeleteConfirmation != base.skipTodoDeleteConfirmation
          ? desired.skipTodoDeleteConfirmation
          : latest.skipTodoDeleteConfirmation,
      bubbleVisibleByDefault:
          desired.bubbleVisibleByDefault != base.bubbleVisibleByDefault
          ? desired.bubbleVisibleByDefault
          : latest.bubbleVisibleByDefault,
      autoUpdate: desired.autoUpdate != base.autoUpdate
          ? desired.autoUpdate
          : latest.autoUpdate,
    );
  }

  static bool _sameTodo(TodoEntry left, TodoEntry right) =>
      jsonEncode(left.toJson()) == jsonEncode(right.toJson());
}

class _WindowsStartup {
  static const _registryKey =
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const _valueName = 'Remielle';

  static Future<void> setEnabled(bool enabled) async {
    if (_isFlutterTest) return;
    if (!Platform.isWindows) {
      throw UnsupportedError('Windows startup is only supported on Windows.');
    }
    final arguments = enabled
        ? [
            'add',
            _registryKey,
            '/v',
            _valueName,
            '/t',
            'REG_SZ',
            '/d',
            '"${Platform.resolvedExecutable}"',
            '/f',
          ]
        : ['delete', _registryKey, '/v', _valueName, '/f'];
    final result = await Process.run('reg.exe', arguments);
    if (result.exitCode != 0) {
      throw ProcessException('reg.exe', arguments, result.stderr.toString());
    }
  }
}

bool get _isFlutterTest => Platform.environment.containsKey('FLUTTER_TEST');
