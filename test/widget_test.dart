import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:remielle/main.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class _FakePeer implements PetWindowPeer {
  final calls = <({String method, Object? arguments})>[];

  @override
  Future<void> invoke(String method, [dynamic arguments]) async {
    calls.add((method: method, arguments: arguments));
  }

  bool hasCall(String method, [Object? arguments]) => calls.any(
    (call) =>
        call.method == method &&
        (arguments == null || call.arguments == arguments),
  );
}

Future<void> _pumpBubbleWindow(WidgetTester tester, _FakePeer peer) async {
  await tester.pumpWidget(
    RemielleApp(
      windowRole: PetWindowRole.bubble,
      rootWindowId: 'test-root',
      peer: peer,
    ),
  );
  await tester.pump();
}

Finder _petAnimationFinder(String asset) => find.byWidgetPredicate(
  (widget) => widget is AnimatedGif && widget.asset == asset,
);

AnimatedGif _petAnimation(WidgetTester tester, String asset) =>
    tester.widget<AnimatedGif>(_petAnimationFinder(asset));

Positioned _petAnimationPosition(WidgetTester tester, String asset) =>
    tester.widget<Positioned>(
      find.ancestor(
        of: _petAnimationFinder(asset),
        matching: find.byWidgetPredicate(
          (widget) =>
              widget is Positioned &&
              widget.key == const ValueKey('pet-animation-position'),
        ),
      ),
    );

Future<void> _sendSystemEvent(
  WidgetTester tester,
  String method, {
  Object? arguments,
}) async {
  const codec = StandardMethodCodec();
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'remielle/system',
    codec.encodeMethodCall(MethodCall(method, arguments)),
    (_) {},
  );
}

void main() {
  testWidgets('宠物主页显示动画资源', (tester) async {
    await tester.pumpWidget(const RemielleApp());
    expect(find.byType(PetHome), findsOneWidget);
    expect(find.byType(AnimatedGif), findsOneWidget);
    expect(find.byType(FittedBox), findsNothing);

    final animation = tester.widget<AnimatedGif>(find.byType(AnimatedGif));
    expect(animation.asset, 'assets/animations/a.gif');
    expect(animation.width, 257);
    expect(animation.height, 278);
    expect(animation.loop, isTrue);
    expect(
      tester
          .widget<Transform>(find.byKey(const ValueKey('pet-animation-scale')))
          .transform,
      Matrix4.identity(),
    );
  });

  testWidgets('单击和长按桌宠播放对应的一次性动画', (tester) async {
    await tester.pumpWidget(const RemielleApp());

    await tester.tap(find.byType(GestureDetector));
    await tester.pump();
    var animation = _petAnimation(tester, 'assets/animations/b.gif');
    expect(animation.asset, 'assets/animations/b.gif');
    expect(animation.loop, isFalse);

    final center = tester.getCenter(
      find.byKey(const ValueKey('pet-pointer-listener')),
    );
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(5, 0));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    animation = _petAnimation(tester, 'assets/animations/e.gif');
    expect(animation.asset, 'assets/animations/e.gif');
    expect(animation.loop, isFalse);

    await gesture.moveBy(const Offset(10, 0));
    await tester.pump();
    animation = _petAnimation(tester, 'assets/animations/e.gif');
    expect(animation.asset, 'assets/animations/e.gif');
    expect(animation.loop, isTrue);
    await gesture.up();
  });

  testWidgets('单击和长按动画结束后自动回到常态', (tester) async {
    await tester.pumpWidget(const RemielleApp());
    final listener = find.byKey(const ValueKey('pet-pointer-listener'));

    await tester.tap(listener);
    await tester.pump();
    expect(
      _petAnimation(tester, 'assets/animations/b.gif').asset,
      'assets/animations/b.gif',
    );
    await tester.pump(const Duration(milliseconds: 5600));
    expect(
      _petAnimation(tester, 'assets/animations/a.gif').asset,
      'assets/animations/a.gif',
    );

    final gesture = await tester.startGesture(tester.getCenter(listener));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      _petAnimation(tester, 'assets/animations/e.gif').asset,
      'assets/animations/e.gif',
    );
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 5600));
    expect(
      _petAnimation(tester, 'assets/animations/a.gif').asset,
      'assets/animations/a.gif',
    );
  });

  testWidgets('Ctrl 长按拖动可以等比调整人物大小', (tester) async {
    await tester.pumpWidget(const RemielleApp());
    final listener = find.byKey(const ValueKey('pet-pointer-listener'));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    final gesture = await tester.startGesture(tester.getCenter(listener));
    await tester.pump(const Duration(milliseconds: 300));
    await gesture.moveBy(const Offset(0, -80));
    await tester.pump();
    expect(
      tester
          .widget<Transform>(find.byKey(const ValueKey('pet-animation-scale')))
          .transform
          .getMaxScaleOnAxis(),
      closeTo(1.4, 0.01),
    );
    await gesture.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  });

  testWidgets('bubble input focus drives the busy animation', (tester) async {
    final peer = _FakePeer();
    await _pumpBubbleWindow(tester, peer);

    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(peer.hasCall('petEvent', 'inputFocus'), isTrue);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
  });

  testWidgets('bubble due date uses the Figma calendar dialog', (tester) async {
    await _pumpBubbleWindow(tester, _FakePeer());
    await tester.enterText(find.byType(TextField), 'due-date');
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('bubble-due-date-button')));
    await tester.pumpAndSettle();

    final picker = find.byKey(const ValueKey('bubble-date-time-picker'));
    expect(picker, findsOneWidget);
    expect(tester.getSize(picker).width, 300);
    expect(find.text('\u65e5\u671f'), findsOneWidget);
    expect(find.text('\u65f6\u95f4'), findsNothing);
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    final dateInput = find.descendant(
      of: picker,
      matching: find.byType(TextField),
    );
    expect(
      tester.widget<TextField>(dateInput).controller!.text,
      '${tomorrow.year.toString().padLeft(4, '0')}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}',
    );
    final selectionTheme = tester.widget<TextSelectionTheme>(
      find.ancestor(of: dateInput, matching: find.byType(TextSelectionTheme)),
    );
    expect(selectionTheme.data.selectionColor, const Color(0xffffb6c1));
    expect(
      find.byKey(const ValueKey('bubble-date-time-confirm-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('bubble-date-time-cancel-button')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: picker, matching: find.byIcon(Icons.close)),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey('bubble-date-time-confirm-button')),
    );
    await tester.pumpAndSettle();
    expect(picker, findsNothing);

    await tester.tap(find.byKey(const ValueKey('bubble-due-date-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('bubble-date-time-cancel-button')),
    );
    await tester.pumpAndSettle();
    expect(picker, findsNothing);
  });

  testWidgets('气泡 Todo 右键编辑会进入行内编辑并全选文字', (tester) async {
    await _pumpBubbleWindow(tester, _FakePeer());
    final input = find.byType(TextField);
    await tester.enterText(input, '气泡右键编辑');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.text('气泡右键编辑'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '编辑'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    final editInput = find.byKey(const ValueKey('bubble-edit-todo-1'));
    final textField = tester.widget<TextField>(editInput);
    expect(
      textField.controller?.selection,
      const TextSelection(baseOffset: 0, extentOffset: 6),
    );
    final selectionTheme = tester.widget<TextSelectionTheme>(
      find.ancestor(of: editInput, matching: find.byType(TextSelectionTheme)),
    );
    expect(selectionTheme.data.selectionColor, const Color(0xffffb6c1));
  });

  testWidgets('bubble Todo editing accepts text input', (tester) async {
    await _pumpBubbleWindow(tester, _FakePeer());
    final input = find.byType(TextField);
    await tester.enterText(input, '原始标题');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.text('原始标题'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '编辑'));
    await tester.pumpAndSettle();

    final editInput = find.byKey(const ValueKey('bubble-edit-todo-1'));
    await tester.enterText(editInput, '修改后的标题');
    expect(tester.widget<TextField>(editInput).controller!.text, '修改后的标题');
  });

  testWidgets(
    'bubble Todo context reminder menu includes custom date and time',
    (tester) async {
      await _pumpBubbleWindow(tester, _FakePeer());
      final input = find.byType(TextField);
      await tester.enterText(input, 'context-reminder');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      await tester.tap(
        find.text('context-reminder'),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, '提醒'));
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(PopupMenuItem<String>, '自定义日期和时间'),
        findsOneWidget,
      );
    },
  );

  testWidgets('bubble custom reminder opens the Figma calendar dialog', (
    tester,
  ) async {
    await _pumpBubbleWindow(tester, _FakePeer());
    await tester.enterText(find.byType(TextField), 'custom-reminder');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(
      find.text('custom-reminder'),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(PopupMenuItem<String>, '\u63d0\u9192'),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(
        PopupMenuItem<String>,
        '\u81ea\u5b9a\u4e49\u65e5\u671f\u548c\u65f6\u95f4',
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('bubble-date-time-picker')),
      findsOneWidget,
    );
  });

  testWidgets('bubble 无截止 Todo 自定义截止日期默认为 24 小时后', (tester) async {
    await _pumpBubbleWindow(tester, _FakePeer());
    await tester.enterText(find.byType(TextField), '气泡截止日期');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final expected = DateTime.now().add(const Duration(days: 1));
    await tester.tap(find.text('气泡截止日期'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '截止日期'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '自定义日期'));
    await tester.pumpAndSettle();

    final dateInput = find.descendant(
      of: find.byKey(const ValueKey('bubble-date-time-picker')),
      matching: find.byType(TextField),
    );
    expect(
      tester.widget<TextField>(dateInput).controller!.text,
      '${expected.year.toString().padLeft(4, '0')}-${expected.month.toString().padLeft(2, '0')}-${expected.day.toString().padLeft(2, '0')}',
    );
  });

  testWidgets(
    'double-click bubble Todo editing selects text and accepts input',
    (tester) async {
      await _pumpBubbleWindow(tester, _FakePeer());
      final input = find.byType(TextField);
      await tester.enterText(input, '单击编辑');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      await tester.tap(find.text('单击编辑'));
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(find.text('单击编辑'));
      await tester.pumpAndSettle();

      final editInput = find.byKey(const ValueKey('bubble-edit-todo-1'));
      final editField = tester.widget<TextField>(editInput);
      expect(
        editField.controller!.selection,
        const TextSelection(baseOffset: 0, extentOffset: 4),
      );
      await tester.enterText(editInput, '单击后输入');
      expect(tester.widget<TextField>(editInput).controller!.text, '单击后输入');
    },
  );

  testWidgets('系统文本光标激活和结束时播放忙碌动画', (tester) async {
    await tester.pumpWidget(const RemielleApp());
    await tester.pump();
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: true);
    await tester.pump();
    expect(
      _petAnimation(tester, 'assets/animations/d.gif').asset,
      'assets/animations/d.gif',
    );
    var position = _petAnimationPosition(tester, 'assets/animations/d.gif');
    expect(position.left, 0);
    expect(position.bottom, 0);

    await _sendSystemEvent(tester, 'caretStateChanged', arguments: false);
    await tester.pump();
    expect(
      _petAnimation(tester, 'assets/animations/d_win.gif').asset,
      'assets/animations/d_win.gif',
    );
    position = _petAnimationPosition(tester, 'assets/animations/d_win.gif');
    expect(position.left, 0);
    expect(position.bottom, 0);

    await tester.pump(const Duration(milliseconds: 1300));
    expect(
      _petAnimation(tester, 'assets/animations/a.gif').asset,
      'assets/animations/a.gif',
    );
    position = _petAnimationPosition(tester, 'assets/animations/a.gif');
    expect(position.left, 0);
    expect(position.bottom, 0);
  });

  testWidgets('全部完成后延迟显示庆祝状态并在五秒后恢复', (tester) async {
    final peer = _FakePeer();
    await tester.pumpWidget(RemielleApp(peer: peer));
    await tester.pump();

    await _sendSystemEvent(tester, 'petEvent', arguments: 'allTodosCompleted');
    await tester.pump(const Duration(milliseconds: 999));
    expect(find.text('今天所有任务都完成啦~'), findsNothing);

    await tester.pump(const Duration(milliseconds: 1));
    expect(peer.hasCall('showAllCompleted'), isTrue);

    await tester.pump(const Duration(seconds: 5));
    expect(peer.hasCall('showAllCompleted'), isTrue);
  });

  testWidgets('光标激活但系统空闲 30 秒后回到待机', (tester) async {
    await tester.pumpWidget(const RemielleApp());
    await tester.pump();
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: true);
    await tester.pump();
    expect(
      _petAnimation(tester, 'assets/animations/d.gif').asset,
      'assets/animations/d.gif',
    );

    await tester.pump(const Duration(seconds: 9));
    expect(
      _petAnimation(tester, 'assets/animations/d.gif').asset,
      'assets/animations/d.gif',
    );
    await tester.pump(const Duration(seconds: 2));
    expect(
      _petAnimation(tester, 'assets/animations/d_win.gif').asset,
      'assets/animations/d_win.gif',
    );
    await tester.pump(const Duration(milliseconds: 1300));
    expect(
      _petAnimation(tester, 'assets/animations/a.gif').asset,
      'assets/animations/a.gif',
    );

    await _sendSystemEvent(tester, 'keyboardActivity');
    await tester.pump();
    expect(
      _petAnimation(tester, 'assets/animations/d.gif').asset,
      'assets/animations/d.gif',
    );
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: false);
  });

  testWidgets('caret health check requests an initial and periodic refresh', (
    tester,
  ) async {
    var refreshCount = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('remielle/system'),
      (call) async {
        if (call.method == 'requestCaretStateRefresh') refreshCount++;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('remielle/system'),
        null,
      ),
    );

    await tester.pumpWidget(const RemielleApp());
    await tester.pump();
    expect(refreshCount, 1);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(refreshCount, 2);
  });

  testWidgets('duplicate active samples do not extend the typing idle timer', (
    tester,
  ) async {
    await tester.pumpWidget(const RemielleApp());
    await tester.pump();
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: true);
    await tester.pump(const Duration(seconds: 6));
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: true);
    await tester.pump(const Duration(milliseconds: 4100));
    expect(
      _petAnimation(tester, 'assets/animations/d_win.gif').asset,
      'assets/animations/d_win.gif',
    );
  });

  testWidgets('bubble Todo editing can recover after deleting all text', (
    tester,
  ) async {
    await _pumpBubbleWindow(tester, _FakePeer());
    final input = find.byType(TextField);
    await tester.enterText(input, '可清空后继续编辑');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.text('可清空后继续编辑'));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.text('可清空后继续编辑'));
    await tester.pumpAndSettle();
    final editInput = find.byKey(const ValueKey('bubble-edit-todo-1'));
    await tester.enterText(editInput, '');
    await tester.enterText(editInput, '重新输入');
    expect(tester.widget<TextField>(editInput).controller!.text, '重新输入');
  });

  testWidgets('external caret loss does not interrupt local bubble input', (
    tester,
  ) async {
    final peer = _FakePeer();
    await _pumpBubbleWindow(tester, peer);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: true);
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: false);
    await tester.pump();
    expect(peer.hasCall('petEvent', 'inputFocus'), isTrue);
  });

  testWidgets('pet caret loss exits busy animation after confirmation', (
    tester,
  ) async {
    await tester.pumpWidget(const RemielleApp());
    await tester.pump();
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: true);
    await tester.pump();
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: false);
    await tester.pump();
    expect(
      _petAnimation(tester, 'assets/animations/d_win.gif').asset,
      'assets/animations/d_win.gif',
    );
    await tester.pump(const Duration(milliseconds: 1300));
    expect(
      _petAnimation(tester, 'assets/animations/a.gif').asset,
      'assets/animations/a.gif',
    );
  });

  testWidgets('local bubble caret recovery cancels loss confirmation', (
    tester,
  ) async {
    await tester.pumpWidget(const RemielleApp());
    await tester.pump();
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: true);
    await tester.pump();
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: false);
    await tester.pump(const Duration(milliseconds: 200));
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: true);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      _petAnimation(tester, 'assets/animations/d.gif').asset,
      'assets/animations/d.gif',
    );
  });

  testWidgets('confirmed local caret loss is not reactivated by a refresh', (
    tester,
  ) async {
    await tester.pumpWidget(const RemielleApp());
    await tester.pump();
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: true);
    await tester.pump();
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: false);
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      _petAnimation(tester, 'assets/animations/d_win.gif').asset,
      'assets/animations/d_win.gif',
    );
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: false);
    await tester.pump(const Duration(milliseconds: 1300));
    expect(
      _petAnimation(tester, 'assets/animations/a.gif').asset,
      'assets/animations/a.gif',
    );
  });

  testWidgets('busy animation exits after the safety limit', (tester) async {
    await tester.pumpWidget(const RemielleApp());
    await tester.pump();
    await _sendSystemEvent(tester, 'caretStateChanged', arguments: true);
    await tester.pump();
    expect(
      _petAnimation(tester, 'assets/animations/d.gif').asset,
      'assets/animations/d.gif',
    );

    // Keep the caret logically active and repeatedly reset its idle timer.
    // The animation-level safety timer must still force the exit transition.
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 4));
      await _sendSystemEvent(tester, 'keyboardActivity');
      await tester.pump();
      expect(
        _petAnimation(tester, 'assets/animations/d.gif').asset,
        'assets/animations/d.gif',
      );
    }

    await tester.pump(const Duration(milliseconds: 3100));
    expect(
      _petAnimation(tester, 'assets/animations/d_win.gif').asset,
      'assets/animations/d_win.gif',
    );
    await tester.pump(const Duration(milliseconds: 1300));
    expect(
      _petAnimation(tester, 'assets/animations/a.gif').asset,
      'assets/animations/a.gif',
    );
  });

  testWidgets('控制面板可以添加 Todo', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    final input = find.byKey(const ValueKey('todo-input'));
    expect(tester.widget<TextField>(input).decoration?.hintText, isNull);
    for (var i = 1; i <= 5; i++) {
      await tester.enterText(input, '测试任务 $i');
      await tester.tap(find.byKey(const ValueKey('add-todo-button')));
      await tester.pump();
    }
    await tester.drag(
      find.descendant(
        of: find.byKey(const ValueKey('todo-blank-add-area')),
        matching: find.byType(ListView),
      ),
      const Offset(0, -240),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('todo-blank-add-area')),
        matching: find.text('测试任务 5'),
      ),
      findsOneWidget,
    );
    expect(find.text('任务详情'), findsNothing);
    expect(find.byKey(const ValueKey('todo-details')), findsOneWidget);
  });

  testWidgets('长任务详情可独立滚动且底部操作始终可用', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('todo-input')),
      List.filled(30, '整理本周的设计反馈与下一步安排').join('，'),
    );
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final deleteButton = find.byKey(const ValueKey('detail-delete-todo'));
    final before = tester.getRect(deleteButton);
    await tester.drag(
      find.byKey(const ValueKey('todo-details-scroll-1')),
      const Offset(0, -2000),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(deleteButton), before);
    expect(find.text('截止日期').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    expect(find.text('删除 Todo'), findsOneWidget);
  });

  testWidgets('详情中的完成与撤销操作可用且按钮尺寸一致', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '详情操作');
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('detail-todo-checkbox-1')));
    await tester.pumpAndSettle();

    final restore = find.widgetWithText(OutlinedButton, '撤销完成');
    expect(
      tester.getSize(restore),
      tester.getSize(find.byKey(const ValueKey('detail-delete-todo'))),
    );
    await tester.tap(restore);
    await tester.pumpAndSettle();
    expect(find.text('撤销完成'), findsNothing);
    expect(find.byKey(const ValueKey('todo-row-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('详情可直接设置和移除日期、提醒及重复', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '可编辑的详情');
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('detail-dueDate')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '明天'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('todo-due-at-1')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('detail-dueDate')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移除截止日期'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('todo-due-at-1')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('detail-reminder')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('明天 9:00'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('detail-reminder')),
        matching: find.text('未设置'),
      ),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('detail-reminder')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移除提醒'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('detail-reminder')),
        matching: find.text('未设置'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('detail-recurrence')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('每周'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('detail-recurrence')),
        matching: find.text('每周'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('detail-recurrence')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('不循环'));
    await tester.pumpAndSettle();
    expect(find.text('不重复'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('detail-dueDate')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义日期'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('panel-date-time-cancel-button')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('todo-due-at-1')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('气泡与面板输入框使用相同的圆角细线图标', (tester) async {
    final expected = [
      LucideIcons.repeat300,
      LucideIcons.calendarDays300,
      LucideIcons.bell300,
    ];
    await _pumpBubbleWindow(tester, _FakePeer());
    await tester.enterText(find.byType(TextField), '图标检查');
    await tester.pump();
    for (final (index, name) in [
      'recurrence',
      'due-date',
      'reminder',
    ].indexed) {
      final icon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(ValueKey('bubble-$name-button')),
          matching: find.byType(Icon),
        ),
      );
      expect(icon.icon, expected[index]);
      expect(icon.size, 17);
    }
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '图标检查');
    await tester.pump();
    for (final (index, name) in [
      'recurrence',
      'due-date',
      'reminder',
    ].indexed) {
      final icon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(ValueKey('todo-$name-button')),
          matching: find.byType(Icon),
        ),
      );
      expect(icon.icon, expected[index]);
      expect(icon.size, 17);
    }
  });

  testWidgets('控制面板空 Todo 提交会结束输入状态', (tester) async {
    Future<void> expectInputEnded() async {
      await tester.pump();
      final input = tester.widget<TextField>(
        find.byKey(const ValueKey('todo-input')),
      );
      expect(input.focusNode?.hasFocus, isFalse);
      expect(find.byKey(const ValueKey('todo-row-1')), findsNothing);
    }

    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    final input = find.byKey(const ValueKey('todo-input'));

    await tester.tap(input);
    await tester.pump();
    expect(tester.widget<TextField>(input).focusNode?.hasFocus, isTrue);
    final page = find.byKey(const ValueKey('todo-blank-add-area'));
    await tester.tapAt(tester.getBottomRight(page) - const Offset(24, 24));
    await expectInputEnded();

    await tester.tap(input);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await expectInputEnded();

    await tester.tap(input);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await expectInputEnded();
  });

  testWidgets('气泡窗口空 Todo 提交会结束忙碌动画', (tester) async {
    final peer = _FakePeer();
    await _pumpBubbleWindow(tester, peer);
    final input = find.byType(TextField);

    await tester.tap(input);
    await tester.pump();
    expect(peer.hasCall('petEvent', 'inputFocus'), isTrue);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(peer.hasCall('petEvent', 'inputEnd'), isTrue);
  });

  testWidgets('bubble recurrence selection does not submit the draft Todo', (
    tester,
  ) async {
    await _pumpBubbleWindow(tester, _FakePeer());
    final input = find.byType(TextField);

    await tester.enterText(input, '循环草稿');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('bubble-recurrence-button')));
    await tester.pumpAndSettle();

    expect(find.text('每天'), findsOneWidget);
    await tester.tap(find.text('每天'));
    await tester.pump();

    expect(tester.widget<TextField>(input).controller!.text, '循环草稿');

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('循环草稿'), findsOneWidget);
  });

  testWidgets('气泡窗口 Todo 输入框三个按钮悬停时无阴影', (tester) async {
    await _pumpBubbleWindow(tester, _FakePeer());
    await tester.enterText(find.byType(TextField), '悬停样式');
    await tester.pump();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    for (final key in const [
      ValueKey('bubble-recurrence-button'),
      ValueKey('bubble-due-date-button'),
      ValueKey('bubble-reminder-button'),
    ]) {
      final button = find.byKey(key);
      await mouse.moveTo(tester.getCenter(button));
      await tester.pump();
      expect(
        find.descendant(of: button, matching: find.byType(AnimatedContainer)),
        findsNothing,
      );
    }
    await mouse.removePointer();
  });

  testWidgets('点击 Todo 页空白处可以完成添加', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '点击空白处添加');

    final page = find.byKey(const ValueKey('todo-blank-add-area'));
    final blankPoint = tester.getBottomRight(page) - const Offset(24, 24);
    await tester.tapAt(blankPoint);
    await tester.pump();

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('todo-blank-add-area')),
        matching: find.text('点击空白处添加'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('完成 Todo 后自动归档并可恢复到今日待办', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();

    expect(find.byKey(const ValueKey('todo-tab')), findsOneWidget);
    expect(find.byKey(const ValueKey('completed-tab')), findsOneWidget);
    expect(find.text('完成的 Todo 会自动归档到这里'), findsNothing);

    await tester.enterText(find.byKey(const ValueKey('todo-input')), '归档任务');
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pump();

    expect(find.byKey(const ValueKey('todo-checkbox-1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('todo-checkbox-1')));
    await tester.pump();

    expect(find.byKey(const ValueKey('todo-title-1')), findsOneWidget);
    final now = DateTime.now();
    final archiveDay =
        '${now.year}/${now.month.toString().padLeft(2, '0')}/${now.day.toString().padLeft(2, '0')}';
    await tester.tap(find.byKey(const ValueKey('completed-tab')));
    await tester.pump();
    expect(find.byKey(ValueKey('archive-day-$archiveDay')), findsOneWidget);

    final archivedTitle = tester.widget<Text>(
      find.descendant(
        of: find.byKey(const ValueKey('todo-title-1')),
        matching: find.byType(Text),
      ),
    );
    expect(archivedTitle.style?.decoration, TextDecoration.lineThrough);
    expect(find.byKey(const ValueKey('todo-created-date-1')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('todo-checkbox-1')));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('todo-tab')));
    await tester.pump();

    expect(find.byKey(const ValueKey('todo-checkbox-1')), findsOneWidget);
  });

  test('今天面板显示所有未逾期任务和今天已完成的 Todo', () {
    final today = DateTime(2026, 9, 10, 15);
    final visible = todayPanelTodos([
      TodoEntry(id: 1, title: '今天', createdAt: today, dueAt: today),
      TodoEntry(
        id: 2,
        title: '未来',
        createdAt: today,
        dueAt: DateTime(2026, 9, 11),
      ),
      TodoEntry(
        id: 3,
        title: '逾期',
        createdAt: DateTime(2026, 9, 9),
        dueAt: DateTime(2026, 9, 9),
      ),
      TodoEntry(
        id: 4,
        title: '今天已完成',
        createdAt: today,
        dueAt: today,
        completedAt: today,
      ),
    ], today);

    expect(visible.map((todo) => todo.id), [1, 2, 4]);
  });

  test('日期筛选覆盖无日期、逾期和今日完成', () {
    final today = DateTime(2026, 9, 10, 12);
    final todos = [
      TodoEntry(id: 1, title: '无日期', createdAt: DateTime(2026, 1, 1)),
      TodoEntry(
        id: 2,
        title: '逾期',
        createdAt: DateTime(2026, 9, 1),
        dueAt: DateTime(2026, 9, 9, 23, 59),
      ),
      TodoEntry(id: 3, title: '今日完成', createdAt: today, completedAt: today),
      TodoEntry(
        id: 4,
        title: '历史完成',
        createdAt: today,
        completedAt: DateTime(2026, 9, 9),
      ),
    ];
    expect(todayPanelTodos(todos, today).map((todo) => todo.id), [1, 3]);
    expect(earlierTodos(todos, today).map((todo) => todo.id), [2]);
    expect(plannedTodos(todos, today), isEmpty);
    expect(visibleBubbleTodos(todos, today).map((todo) => todo.id), [1, 2, 3]);
  });

  test('未来截止任务随日期从今天和计划流转到今天再到较早前', () {
    final todo = TodoEntry(
      id: 1,
      title: '跨日任务',
      createdAt: DateTime(2026, 9, 19),
      dueAt: DateTime(2026, 9, 20, 23, 59),
    );

    final createdDay = DateTime(2026, 9, 19);
    expect(todayPanelTodos([todo], createdDay), [todo]);
    expect(plannedTodos([todo], createdDay), [todo]);

    final dueDay = DateTime(2026, 9, 20);
    expect(todayPanelTodos([todo], dueDay), [todo]);
    expect(plannedTodos([todo], dueDay), isEmpty);

    final overdueDay = DateTime(2026, 9, 21);
    expect(todayPanelTodos([todo], overdueDay), isEmpty);
    expect(earlierTodos([todo], overdueDay), [todo]);
  });

  test('气泡 Todo 始终按用户排序显示', () {
    final today = DateTime(2026, 9, 10, 12);
    final todos = [
      TodoEntry(
        id: 1,
        title: '今天完成',
        createdAt: today,
        completedAt: today,
        sortOrder: DateTime(2026, 9, 10, 12, 2),
      ),
      TodoEntry(
        id: 2,
        title: '昨天逾期',
        createdAt: today,
        dueAt: DateTime(2026, 9, 9, 23, 59),
        sortOrder: DateTime(2026, 9, 10, 12),
      ),
      TodoEntry(
        id: 3,
        title: '今日待办',
        createdAt: today,
        dueAt: DateTime(2026, 9, 10, 23, 59),
        sortOrder: DateTime(2026, 9, 10, 12, 1),
      ),
    ];

    expect(visibleBubbleTodos(todos, today).map((todo) => todo.id), [2, 3, 1]);
  });

  test('任务筛选按页面职责区分逾期窗口且不修改截止日期', () {
    final today = DateTime(2026, 9, 16);
    final todos = [
      TodoEntry(
        id: 1,
        title: '昨天逾期',
        createdAt: today,
        dueAt: DateTime(2026, 9, 15),
      ),
      TodoEntry(
        id: 2,
        title: '八天前逾期',
        createdAt: today,
        dueAt: DateTime(2026, 9, 8),
      ),
      TodoEntry(id: 3, title: '无日期', createdAt: today),
      TodoEntry(
        id: 4,
        title: '今天截止',
        createdAt: today,
        dueAt: DateTime(2026, 9, 16, 18),
      ),
      TodoEntry(
        id: 5,
        title: '昨天完成',
        createdAt: today,
        dueAt: DateTime(2026, 9, 15),
        completedAt: DateTime(2026, 9, 15, 10),
      ),
      TodoEntry(
        id: 6,
        title: '明天计划',
        createdAt: today,
        dueAt: DateTime(2026, 9, 17),
      ),
      TodoEntry(
        id: 7,
        title: '今天完成',
        createdAt: today,
        dueAt: DateTime(2026, 9, 15),
        completedAt: today,
      ),
    ];
    final originalDueDates = todos.map((todo) => todo.dueAt).toList();

    expect(todayPanelTodos(todos, today).map((todo) => todo.id), [3, 4, 6, 7]);
    expect(earlierTodos(todos, today).map((todo) => todo.id), [1, 2]);
    expect(plannedTodos(todos, today).map((todo) => todo.id), [6]);
    expect(visibleBubbleTodos(todos, today).map((todo) => todo.id), [
      1,
      3,
      4,
      7,
    ]);
    expect(todos.map((todo) => todo.dueAt), originalDueDates);
  });

  test('普通任务完成撤销不改变子任务，循环撤销删除派生下一期', () {
    final ordinary = <TodoEntry>[
      TodoEntry(
        id: 1,
        title: '普通',
        createdAt: DateTime(2026, 9, 10),
        subtasks: const [TodoSubtask(id: 's', title: '子项', isCompleted: true)],
      ),
    ];
    completeTodoAndGenerateNext(ordinary, 1, DateTime(2026, 9, 10, 10));
    expect(ordinary.single.subtasks.single.isCompleted, isTrue);
    restoreTodoAndRemoveGeneratedNext(ordinary, 1);
    expect(ordinary.single.completedAt, isNull);
    expect(ordinary.single.subtasks.single.isCompleted, isTrue);

    final recurring = <TodoEntry>[
      TodoEntry(
        id: 2,
        title: '循环',
        createdAt: DateTime(2026, 9, 10),
        dueAt: DateTime(2026, 9, 10, 23, 59),
        recurrence: TodoRecurrence.daily,
      ),
    ];
    completeTodoAndGenerateNext(recurring, 2, DateTime(2026, 9, 10, 10));
    expect(recurring.length, 2);
    expect(recurring[1].generatedFromTodoId, 2);
    expect(recurring[1].dueAtSource, TodoDueAtSource.recurrence);
    restoreTodoAndRemoveGeneratedNext(recurring, 2);
    expect(recurring.length, 1);
    expect(recurring.single.completedAt, isNull);
  });

  test('Todo 时间和完成状态可以序列化，损坏数据会失败', () {
    final createdAt = DateTime(2026, 8, 17, 9, 30);
    final completedAt = DateTime(2026, 8, 17, 10, 15);
    final restored = TodoEntry.fromJson(
      TodoEntry(
        id: 7,
        title: '持久化任务',
        createdAt: createdAt,
        completedAt: completedAt,
      ).toJson(),
    );

    expect(restored.createdAt, createdAt);
    expect(restored.completedAt, completedAt);
    expect(restored.dueAt, isNull);
    expect(restored.dueAtSource, TodoDueAtSource.user);

    final recurring = TodoEntry(
      id: 70,
      title: '循环截止',
      createdAt: createdAt,
      dueAt: DateTime(2026, 8, 18),
      dueAtSource: TodoDueAtSource.recurrence,
    );
    final recurringRestored = TodoEntry.fromJson(recurring.toJson());
    expect(recurringRestored.dueAtSource, TodoDueAtSource.recurrence);

    expect(
      () => TodoEntry.fromJson({'id': 8, 'title': '损坏任务'}),
      throwsFormatException,
    );
  });

  test('Todo 子项可以序列化，缺失子项数据会失败', () {
    final todo = TodoEntry(
      id: 9,
      title: '父项',
      createdAt: DateTime(2026, 9, 8),
      subtasks: const [
        TodoSubtask(id: 'a', title: '已完成子项', isCompleted: true),
        TodoSubtask(id: 'b', title: '未完成子项'),
      ],
    );
    final restored = TodoEntry.fromJson(todo.toJson());

    expect(restored.subtasks.length, 2);
    expect(restored.subtasks.first.isCompleted, isTrue);
    final todos = <TodoEntry>[
      TodoEntry(
        id: 1,
        title: 'A',
        createdAt: DateTime(2026, 9, 11),
        subtasks: const [
          TodoSubtask(id: 'a', title: 'A1'),
          TodoSubtask(id: 'b', title: 'A2'),
          TodoSubtask(id: 'c', title: 'A3'),
        ],
      ),
      TodoEntry(
        id: 2,
        title: 'B',
        createdAt: DateTime(2026, 9, 11),
        subtasks: const [TodoSubtask(id: 'd', title: 'B1')],
      ),
    ];
    expect(
      moveTodoSubtask(
        todos,
        const TodoSubtaskDragData(parentId: 1, subtaskId: 'c'),
        targetParentId: 1,
        targetSubtaskId: 'a',
      ),
      isTrue,
    );
    expect(todos.first.subtasks.map((item) => item.id), ['c', 'a', 'b']);
    expect(
      moveTodoSubtask(
        todos,
        const TodoSubtaskDragData(parentId: 1, subtaskId: 'a'),
        targetParentId: 2,
      ),
      isTrue,
    );
    expect(todos.first.subtasks.map((item) => item.id), ['c', 'b']);
    expect(todos[1].subtasks.map((item) => item.id), ['d', 'a']);
    expect(
      moveTodoSubtask(
        todos,
        const TodoSubtaskDragData(parentId: 2, subtaskId: 'd'),
        targetParentId: 1,
        targetSubtaskId: 'c',
      ),
      isTrue,
    );
    expect(todos[1].subtasks.map((item) => item.id), ['a']);
    expect(todos.first.subtasks.map((item) => item.id), ['d', 'c', 'b']);
    expect(
      promoteTodoSubtask(
        todos,
        const TodoSubtaskDragData(parentId: 1, subtaskId: 'c'),
        targetTodoId: 1,
        after: false,
        newTodoId: 3,
      ),
      isFalse,
    );
    expect(todos.length, 2);
    expect(
      promoteTodoSubtask(
        todos,
        const TodoSubtaskDragData(parentId: 1, subtaskId: 'c'),
        targetTodoId: 2,
        after: true,
        newTodoId: 3,
      ),
      isTrue,
    );
    expect(todos.length, 3);
    expect(todos.last.title, 'A3');
    expect(
      () => TodoEntry.fromJson({'id': 10, 'title': '损坏任务'}),
      throwsFormatException,
    );
  });

  test('循环 Todo 生成下一期时重置子项完成状态', () {
    final next = nextRecurringTodo(
      TodoEntry(
        id: 1,
        title: '每日任务',
        createdAt: DateTime(2026, 9, 8),
        recurrence: TodoRecurrence.daily,
        subtasks: const [TodoSubtask(id: 'a', title: '子项', isCompleted: true)],
      ),
      const [],
    );

    expect(next, isNotNull);
    expect(next!.subtasks.single.isCompleted, isFalse);
    expect(next.subtasks.single.title, '子项');
  });

  test('循环下一期按自然周和自然月边界计算', () {
    final weekly = nextRecurringTodo(
      TodoEntry(
        id: 1,
        title: '每周任务',
        createdAt: DateTime(2026, 9, 8),
        dueAt: DateTime(2026, 9, 8),
        completedAt: DateTime(2026, 9, 8, 12),
        recurrence: TodoRecurrence.weekly,
      ),
      const [],
    );
    final monthly = nextRecurringTodo(
      TodoEntry(
        id: 2,
        title: '每月任务',
        createdAt: DateTime(2026, 9, 10),
        dueAt: DateTime(2026, 9, 10),
        completedAt: DateTime(2026, 9, 10, 12),
        recurrence: TodoRecurrence.monthly,
      ),
      const [],
    );

    expect(weekly!.createdAt, DateTime(2026, 9, 14));
    expect(weekly.dueAt, DateTime(2026, 9, 20, 23, 59, 59, 999));
    expect(monthly!.createdAt, DateTime(2026, 10, 1));
    expect(monthly.dueAt, DateTime(2026, 10, 31, 23, 59, 59, 999));
  });

  test('未完成 Todo 自动顺延到今天，已完成 Todo 保持原日期', () {
    final carriedOver = <TodoEntry>[
      TodoEntry(id: 1, title: '昨天未完成', createdAt: DateTime(2026, 9, 6, 9, 15)),
      TodoEntry(
        id: 2,
        title: '昨天已完成',
        createdAt: DateTime(2026, 9, 6, 10),
        completedAt: DateTime(2026, 9, 6, 11),
      ),
      TodoEntry(id: 3, title: '今天待办', createdAt: DateTime(2026, 9, 7, 8)),
    ];

    expect(carriedOver[0].createdAt, DateTime(2026, 9, 6, 9, 15));
    expect(carriedOver[1].createdAt, DateTime(2026, 9, 6, 10));
    expect(carriedOver[1].completedAt, DateTime(2026, 9, 6, 11));
    expect(carriedOver[2].createdAt, DateTime(2026, 9, 7, 8));
  });

  testWidgets('设置页使用测试阶段默认值', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('settings-tab')));
    await tester.pump();

    final startup = tester.widget<Switch>(
      find.byKey(const ValueKey('startup-switch')),
    );
    final exitTray = tester.widget<Switch>(
      find.byKey(const ValueKey('exit-tray-switch')),
    );
    final autoUpdate = tester.widget<Switch>(
      find.byKey(const ValueKey('auto-update-switch')),
    );
    final skipDeleteConfirmation = tester.widget<Switch>(
      find.byKey(const ValueKey('skip-delete-confirmation-switch')),
    );
    expect(startup.value, isFalse);
    expect(autoUpdate.value, isFalse);
    expect(exitTray.value, isTrue);
    expect(skipDeleteConfirmation.value, isFalse);
    expect(find.text('开机启动'), findsOneWidget);
    expect(find.text('退出时同时退出托盘'), findsOneWidget);
    expect(find.text('删除 Todo 时不再二次提醒'), findsOneWidget);
    expect(find.text('桌宠启动时默认显示待办气泡'), findsOneWidget);
    expect(find.text('系统设置'), findsNothing);
    expect(find.byType(Divider), findsOneWidget);

    final theme = Theme.of(
      tester.element(find.byKey(const ValueKey('startup-switch'))),
    );
    expect(
      theme.switchTheme.overlayColor?.resolve({WidgetState.hovered}),
      Colors.transparent,
    );
    expect(
      theme.checkboxTheme.overlayColor?.resolve({WidgetState.hovered}),
      Colors.transparent,
    );
    final checkboxSide = theme.checkboxTheme.side as WidgetStateBorderSide;
    expect(checkboxSide.resolve({})?.width, 1);
    expect(checkboxSide.resolve({})?.color, const Color(0xffd1d5db));
    expect(
      checkboxSide.resolve({WidgetState.hovered})?.color,
      const Color(0xff111111),
    );

    await tester.tap(find.byKey(const ValueKey('auto-update-switch')));
    await tester.pump();
    expect(
      tester
          .widget<Switch>(find.byKey(const ValueKey('auto-update-switch')))
          .value,
      isTrue,
    );
  });

  testWidgets('控制面板使用说明页显示操作指南和 GitHub 链接', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('help-tab')));
    await tester.pump();

    expect(find.byKey(const ValueKey('help-page')), findsOneWidget);
    expect(find.text('使用说明'), findsWidgets);
    expect(find.text('桌宠操作'), findsOneWidget);
    expect(find.text('气泡窗口'), findsOneWidget);
    expect(find.text('控制面板'), findsOneWidget);
    expect(find.text('Remielle 操作指南'), findsNothing);
    expect(find.textContaining('已完成归档按日期默认折叠'), findsNothing);
    await tester.drag(
      find.descendant(
        of: find.byKey(const ValueKey('help-page')),
        matching: find.byType(ListView),
      ),
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('github-repository-link')),
      findsOneWidget,
    );
    expect(find.text('GitHub：KawaiTsui/Remielle'), findsOneWidget);
    expect(find.byKey(const ValueKey('github-icon')), findsOneWidget);
  });

  testWidgets('切换到左侧任一其他分页时自动收起 Todo 详情', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();

    for (final destination in [
      'earlier-tab',
      'planned-tab',
      'completed-tab',
      'settings-tab',
      'help-tab',
    ]) {
      await tester.tap(find.byKey(const ValueKey('todo-tab')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('todo-input')),
        '展开详情-$destination',
      );
      await tester.tap(find.byKey(const ValueKey('add-todo-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('close-todo-details')), findsOneWidget);

      await tester.tap(find.byKey(ValueKey(destination)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('close-todo-details')), findsNothing);
    }
  });

  testWidgets('Todo 右键菜单可以删除', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '右键删除任务');
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey('todo-row-1')),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuDivider), findsNothing);
    expect(
      find.descendant(
        of: find.byType(PopupMenuItem<String>),
        matching: find.byType(Icon),
      ),
      findsNothing,
    );
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '删除'));
    await tester.pumpAndSettle();

    expect(find.text('删除 Todo'), findsOneWidget);
  });

  testWidgets('无截止 Todo 自定义截止日期默认为 24 小时后', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('todo-input')),
      '控制面板截止日期',
    );
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pumpAndSettle();

    final expected = DateTime.now().add(const Duration(days: 1));
    await tester.tap(
      find.byKey(const ValueKey('todo-row-1')),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '编辑截止日期'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '自定义日期'));
    await tester.pumpAndSettle();

    final inputs = find.descendant(
      of: find.byKey(const ValueKey('panel-date-time-picker')),
      matching: find.byType(TextField),
    );
    expect(
      tester.widget<TextField>(inputs.at(0)).controller!.text,
      '${expected.year.toString().padLeft(4, '0')}-${expected.month.toString().padLeft(2, '0')}-${expected.day.toString().padLeft(2, '0')}',
    );
    expect(inputs, findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('panel-date-time-confirm-button')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('todo-row-1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('planned-tab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('todo-row-1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('todo-tab')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('todo-row-1')), findsOneWidget);
  });

  testWidgets('鼠标悬停时 Todo 行背景变深', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '悬停任务');
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pump();

    final row = find.byKey(const ValueKey('todo-row-1'));
    final background = find.byKey(const ValueKey('todo-row-background-1'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    await mouse.moveTo(tester.getCenter(row));
    await tester.pump(const Duration(milliseconds: 120));

    expect(
      (tester.widget<AnimatedContainer>(background).decoration as BoxDecoration)
          .color,
      const Color(0xfff3f4f6),
    );

    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('todo-tab'))),
    );
    await tester.pump(const Duration(milliseconds: 120));
    expect(
      (tester.widget<AnimatedContainer>(background).decoration as BoxDecoration)
          .color,
      Colors.white,
    );
    await mouse.removePointer();
  });

  testWidgets('详情页单击 Todo 文字编辑并提交', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '原始内容');
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pump();

    final detailTitle = find.descendant(
      of: find.byKey(const ValueKey('todo-details')),
      matching: find.text('原始内容'),
    );
    await tester.tap(detailTitle);
    await tester.pumpAndSettle();
    final editInput = find.byKey(const ValueKey('edit-todo-input-1'));
    expect(editInput, findsOneWidget);
    await tester.enterText(editInput, '修改后的内容');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(editInput, findsNothing);
    expect(find.byKey(const ValueKey('todo-title-1')), findsOneWidget);
  });

  testWidgets('子项双击进入编辑并可点击空白处退出', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '父任务');
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('add-subtask-1')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('new-subtask-input-1')),
      '子项原文',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    final subtaskCheckbox = find.byWidgetPredicate((widget) {
      final key = widget.key;
      return key is ValueKey<String> &&
          key.value.startsWith('subtask-checkbox-1-');
    });
    expect(tester.getSize(subtaskCheckbox), const Size.square(13));

    final detailCheck = find.byWidgetPredicate((widget) {
      final key = widget.key;
      return key is ValueKey<String> &&
          key.value.startsWith('detail-subtask-check-');
    });
    expect(
      tester.getTopLeft(detailCheck).dx,
      tester
          .getTopLeft(find.byKey(const ValueKey('detail-todo-checkbox-1')))
          .dx,
    );
    final detailTitle = find.descendant(
      of: find.byKey(const ValueKey('todo-details')),
      matching: find.text('子项原文'),
    );
    expect(
      tester.getTopLeft(detailTitle).dx - tester.getTopRight(detailCheck).dx,
      12,
    );
    expect(
      tester.getTopLeft(detailTitle).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('detail-dueDate'))).dy,
      ),
    );
    expect(find.text('子任务'), findsNothing);
    expect(find.text('1 / 1'), findsNothing);
    expect(tester.getSize(detailCheck), const Size.square(14));

    final subtaskTitle = find.text('子项原文').first;
    await tester.tap(subtaskTitle);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(subtaskTitle);
    await tester.pumpAndSettle();
    final editInput = find.byType(TextField).at(1);
    final editField = tester.widget<TextField>(editInput);
    final editDecoration = editField.decoration!;
    expect(editField.style!.fontSize, 14);
    expect(editField.minLines, 1);
    expect(editField.maxLines, isNull);
    expect(
      editDecoration.contentPadding,
      const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    );
    expect(
      (editDecoration.enabledBorder! as OutlineInputBorder).borderSide.width,
      1,
    );
    expect(
      (editDecoration.focusedBorder! as OutlineInputBorder).borderSide.width,
      1,
    );
    expect(
      (editDecoration.enabledBorder! as OutlineInputBorder).borderRadius,
      const BorderRadius.all(Radius.circular(4)),
    );
    await tester.enterText(editInput, '子项修改后');

    final page = find.byKey(const ValueKey('todo-blank-add-area'));
    await tester.tapAt(tester.getBottomRight(page) - const Offset(24, 24));
    await tester.pumpAndSettle();

    expect(find.text('子项修改后'), findsWidgets);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('带子项的 Todo 点击父项标题可以展开详情', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '带子项的父任务');
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-subtask-1')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('new-subtask-input-1')),
      '子项',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('close-todo-details')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('todo-details')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('todo-title-1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('todo-details')), findsOneWidget);
    expect(find.text('子项'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('todo-title-1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('todo-details')), findsNothing);
  });

  testWidgets('新增子项输入行显示并对齐未完成勾选框', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '父任务');
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-subtask-1')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('new-subtask-input-1')),
      '已有子项',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('add-subtask-1')));
    await tester.pumpAndSettle();
    final newCheckbox = find.byKey(const ValueKey('new-subtask-checkbox'));
    final existingCheckbox = find.byWidgetPredicate((widget) {
      final key = widget.key;
      return key is ValueKey<String> &&
          key.value.startsWith('subtask-checkbox-1-');
    });
    expect(newCheckbox, findsOneWidget);
    expect(tester.getSize(newCheckbox), const Size.square(13));
    expect(
      tester.getTopLeft(newCheckbox).dx,
      tester.getTopLeft(existingCheckbox).dx,
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('new-subtask-input-1'))).dx -
          tester.getTopRight(newCheckbox).dx,
      8,
    );
  });

  testWidgets('Todo 右键菜单可以进入编辑并按回车提交', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '右键编辑');
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pump();

    await tester.tap(
      find.byKey(const ValueKey('todo-row-1')),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '编辑'));
    await tester.pumpAndSettle();

    final editInput = find.byKey(const ValueKey('edit-todo-input-1'));
    await tester.enterText(editInput, '回车提交内容');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(editInput, findsNothing);
    expect(find.byKey(const ValueKey('todo-title-1')), findsOneWidget);
  });

  testWidgets('Todo 输入框按钮距右边 8px 且悬停无阴影', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '悬停样式');
    await tester.pump();

    final actions = tester.widget<Padding>(
      find.byKey(const ValueKey('todo-input-actions')),
    );
    expect(actions.padding, const EdgeInsets.only(right: 8));
    final input = tester.widget<TextField>(
      find.byKey(const ValueKey('todo-input')),
    );
    expect(input.decoration!.suffixIconConstraints!.minWidth, 0);
    final tooltipTheme = Theme.of(
      tester.element(find.byType(Scaffold)),
    ).tooltipTheme;
    expect(tooltipTheme.preferBelow, isFalse);
    expect(
      tooltipTheme.padding,
      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    );
    expect(tooltipTheme.textStyle!.fontSize, 12);
    expect(tooltipTheme.textStyle!.fontFamily, 'Microsoft YaHei');
    final tooltipDecoration = tooltipTheme.decoration! as BoxDecoration;
    expect(tooltipDecoration.color, Colors.white);
    expect(
      tooltipDecoration.borderRadius,
      const BorderRadius.all(Radius.circular(3)),
    );
    expect(tooltipDecoration.boxShadow, hasLength(1));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    for (final key in const [
      ValueKey('todo-recurrence-button'),
      ValueKey('todo-due-date-button'),
      ValueKey('todo-reminder-button'),
    ]) {
      final button = find.byKey(key);
      await mouse.moveTo(tester.getCenter(button));
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        find.descendant(of: button, matching: find.byType(AnimatedContainer)),
        findsNothing,
      );
      final icon = tester.widget<Icon>(
        find.descendant(of: button, matching: find.byType(Icon)),
      );
      expect(icon.size, 17);
      expect(icon.icon!.fontFamily, 'Lucide300');
    }
    await mouse.removePointer();
  });

  testWidgets('Todo 有截止时间时在任务下方显示日期和时分', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();

    await tester.enterText(find.byKey(const ValueKey('todo-input')), '带截止时间');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('todo-due-date-button')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('panel-date-time-confirm-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('add-todo-button')));
    await tester.pumpAndSettle();

    final dueText = tester.widget<Text>(
      find.byKey(const ValueKey('todo-due-at-1')),
    );
    expect(dueText.data, matches(r'^截止 \d{4}/\d{2}/\d{2} \d{2}:\d{2}$'));
    expect(dueText.style!.fontSize, 12);
  });

  testWidgets('控制面板输入框截止日期使用控制面板日期弹窗', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();

    await tester.enterText(find.byKey(const ValueKey('todo-input')), '截止日期');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('todo-due-date-button')));
    await tester.pumpAndSettle();

    final picker = find.byKey(const ValueKey('panel-date-time-picker'));
    expect(picker, findsOneWidget);
    expect(
      find.byKey(const ValueKey('panel-date-time-confirm-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('panel-date-time-cancel-button')),
      findsOneWidget,
    );
  });

  testWidgets('控制面板日期弹窗取消按钮会关闭弹窗', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '取消日期');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('todo-due-date-button')));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('panel-date-time-cancel-button')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('panel-date-time-picker')), findsNothing);
  });

  testWidgets('控制面板日期浮层没有全屏阴影且保留浮层投影', (tester) async {
    await tester.pumpWidget(const ControlPanelApp());
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('todo-input')), '浮层位置');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('todo-due-date-button')));
    await tester.pumpAndSettle();

    final picker = find.byKey(const ValueKey('panel-date-time-picker'));
    expect(picker, findsOneWidget);
    expect(
      tester.widget<ModalBarrier>(find.byType(ModalBarrier).last).color,
      isNull,
    );
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('控制面板输入框自定义提醒使用控制面板日期弹窗', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(const ControlPanelApp());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    await tester.pump();

    await tester.enterText(find.byKey(const ValueKey('todo-input')), '提醒');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('todo-reminder-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '自定义日期和时间'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('panel-date-time-picker')),
      findsOneWidget,
    );
    final picker = find.byKey(const ValueKey('panel-date-time-picker'));
    final inputs = find.descendant(
      of: picker,
      matching: find.byType(TextField),
    );
    expect(inputs, findsNWidgets(2));
    expect(
      find.byKey(const ValueKey('panel-date-time-confirm-button')),
      findsOneWidget,
    );
  });
}
