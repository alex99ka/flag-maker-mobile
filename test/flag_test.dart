import 'dart:async';
import 'dart:ui' as ui;

import 'package:flag_maker_mobile/core/errors.dart';
import 'package:flag_maker_mobile/flag/api.dart';
import 'package:flag_maker_mobile/flag/build_screen.dart';
import 'package:flag_maker_mobile/flag/editor_screen.dart';
import 'package:flag_maker_mobile/flag/flag_form.dart';
import 'package:flag_maker_mobile/flag/history.dart';
import 'package:flag_maker_mobile/flag/live_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('history', () {
    final t0 = DateTime(2026, 12, 16, 12);

    test('undo and redo walk the steps; a new change drops the redo', () {
      final h = DesignHistory({'a': 1, 'b': 'x'});
      h.set('a', 2, now: t0);
      h.set('b', 'y', now: t0.add(const Duration(seconds: 5)));
      h.undo();
      expect(h.value, {'a': 2, 'b': 'x'});
      h.undo();
      expect(h.value, {'a': 1, 'b': 'x'});
      expect(h.canUndo, isFalse);
      h.redo();
      expect(h.value['a'], 2);
      h.set('a', 9, now: t0.add(const Duration(seconds: 9)));
      expect(h.canRedo, isFalse);
    });

    test('a quick run on one field is one step; another field is a new one', () {
      final h = DesignHistory({'w': 100.0, 'h': 50.0});
      for (var i = 1; i <= 10; i++) {
        h.set('w', 100.0 + i, now: t0.add(Duration(milliseconds: 100 * i)));
      }
      h.set('h', 60.0, now: t0.add(const Duration(milliseconds: 1100)));
      h.undo();
      expect(h.value, {'w': 110.0, 'h': 50.0});
      h.undo();
      expect(h.value, {'w': 100.0, 'h': 50.0});
    });

    test('no step for a value that did not change, lists compared by content', () {
      final h = DesignHistory({'names': ['א']});
      h.set('names', ['א'], now: t0);
      expect(h.canUndo, isFalse);
    });

    test('keeps at most ${DesignHistory.limit} steps', () {
      final h = DesignHistory({'n': 0});
      for (var i = 1; i <= DesignHistory.limit + 50; i++) {
        h.set('n', i, now: t0.add(Duration(minutes: i)));
      }
      var undos = 0;
      while (h.canUndo) {
        h.undo();
        undos++;
      }
      expect(undos, DesignHistory.limit);
      expect(h.value['n'], 50);
    });
  });

  group('live preview', () {
    test('waits for a pause, and a late older answer never replaces a newer one', () async {
      final asked = <int>[];
      final answers = <int, Completer<Preview>>{};
      final live = LivePreview(
        delay: const Duration(milliseconds: 20),
        fetch: (o) {
          final n = o['n'] as int;
          asked.add(n);
          return (answers[n] = Completer<Preview>()).future;
        },
      );
      live.update({'n': 1});
      live.update({'n': 2}); // within the pause: 1 is never asked
      await Future<void>.delayed(const Duration(milliseconds: 40));
      live.update({'n': 3});
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(asked, [2, 3]);
      answers[3]!.complete(Preview(Uint8List(0), 3, 0));
      await Future<void>.delayed(Duration.zero);
      answers[2]!.complete(Preview(Uint8List(0), 2, 0));
      await Future<void>.delayed(Duration.zero);
      expect(live.picture!.widthMm, 3);
      expect(live.loading, isFalse);
    });

    test('a refusal keeps the last picture and says why', () async {
      var fail = false;
      final live = LivePreview(
        delay: Duration.zero,
        fetch: (_) async => fail
            ? throw const ServerException(422, '{"detail": {"code": "M1", "message": "צר מדי"}}')
            : Preview(Uint8List(0), 7, 0),
      );
      live.update({});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      fail = true;
      live.update({});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(live.picture!.widthMm, 7);
      expect((live.error!.code, live.error!.why), ('M1', 'צר מדי'));
    });
  });

  group('form', () {
    final sections = <Map<String, dynamic>>[
      {
        'id': 'names',
        'title': 'שמות',
        'fields': [
          {'key': 'first', 'kind': 'text', 'label': 'שם ראשון', 'max_length': 40},
          {'key': 'heart', 'kind': 'bool', 'label': 'לב'},
          {'key': 'font_mm', 'kind': 'number', 'label': 'גובה אות', 'min': 8, 'max': 18, 'step': 0.5, 'unit': 'mm', 'percent': false},
          {'key': 'heart_scale', 'kind': 'number', 'label': 'גודל הלב', 'min': 0.25, 'max': 3, 'step': 0.05, 'unit': '%', 'percent': true},
        ],
      },
    ];

    Future<DesignHistory> pump(WidgetTester tester) async {
      final h = DesignHistory({'first': 'דנה', 'heart': false, 'font_mm': 18.0, 'heart_scale': 1.0});
      await tester.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Focus(
            autofocus: true,
            onKeyEvent: (_, e) => undoKeys(h, e),
            child: Scaffold(body: SingleChildScrollView(child: FlagForm(sections: sections, history: h))),
          ),
        ),
      ));
      return h;
    }

    testWidgets('edits reach the history, and undo reaches the boxes', (tester) async {
      final h = await pump(tester);
      expect(find.text('100 %'), findsOneWidget); // heart_scale 1.0 shown as percent
      await tester.enterText(find.byType(TextField), 'רון');
      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(h.value['first'], 'רון');
      expect(h.value['heart'], isTrue);
      h.undo();
      h.undo();
      await tester.pump();
      expect(find.text('דנה'), findsOneWidget);
    });

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key, List<LogicalKeyboardKey> held) async {
      for (final k in held) {
        await tester.sendKeyDownEvent(k);
      }
      await tester.sendKeyEvent(key);
      for (final k in held) {
        await tester.sendKeyUpEvent(k);
      }
      await tester.pump();
    }

    testWidgets('keyboard: Ctrl or Cmd with Z undoes, Y and Shift+Z redo', (tester) async {
      final h = await pump(tester);
      for (final mod in [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.metaLeft]) {
        h.set('heart', true);
        await press(tester, LogicalKeyboardKey.keyZ, [mod]);
        expect(h.value['heart'], isFalse);
        await press(tester, LogicalKeyboardKey.keyY, [mod]);
        expect(h.value['heart'], isTrue);
        await press(tester, LogicalKeyboardKey.keyZ, [mod]);
        await press(tester, LogicalKeyboardKey.keyZ, [mod, LogicalKeyboardKey.shiftLeft]);
        expect(h.value['heart'], isTrue);
        h.undo();
      }
    });

    testWidgets('keyboard: in a text box Ctrl+Z leaves the rest of the design alone', (tester) async {
      final h = await pump(tester);
      h.set('heart', true);
      await tester.pump();
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await press(tester, LogicalKeyboardKey.keyZ, [LogicalKeyboardKey.controlLeft]);
      expect(h.value['heart'], isTrue);
    });

    testWidgets('+ stops at the top of the range, − steps by the field step', (tester) async {
      final h = await pump(tester);
      final plus = find.ancestor(of: find.byTooltip('יותר').first, matching: find.byType(IconButton));
      expect(tester.widget<IconButton>(plus).onPressed, isNull); // already 18, the max
      await tester.tap(find.byTooltip('פחות').first);
      await tester.pump();
      expect(h.value['font_mm'], 17.5);
    });
  });

  testWidgets('the 3D turns: a drag of 8 px is one turn, the arrows step one', (tester) async {
    final png = (await tester.runAsync(() async {
      final r = ui.PictureRecorder();
      Canvas(r).drawRect(const Rect.fromLTWH(0, 0, 60, 60), Paint());
      final img = await r.endRecording().toImage(60, 60);
      return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    }))!;
    await tester.pumpWidget(MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: SpinViewer(png)))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    String label() => tester.getSemantics(find.byType(SpinViewer)).label;
    expect(find.bySemanticsLabel(RegExp('סיבוב 0 מעלות')), findsOneWidget);
    await tester.dragFrom(tester.getCenter(find.byType(SpinViewer)), const Offset(17, 0), touchSlopX: 0);
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('סיבוב 20 מעלות')), findsOneWidget);
    await tester.tap(find.byTooltip('סיבוב לצד השני'));
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('סיבוב 10 מעלות')), findsOneWidget, reason: label());
  });

  test('the quote reads in shekels, hours and grams, and says which colours have no price', () {
    expect(estimateText(null), isNull);
    expect(
      estimateText({'printMinutes': 80, 'grams': 51.6, 'suggestedAgorot': 4410, 'costAgorot': 2950, 'unpriced': ['red']}),
      '≈ 52 גרם · 1:20 שעות הדפסה · מחיר מוצע ₪45 (עלות ₪30) · בלי מחיר ל: red',
    );
  });

  testWidgets('versions: newest first, one without settings cannot be picked', (tester) async {
    Map<String, dynamic>? picked;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            child: const Text('פתח'),
            onPressed: () async => picked = await showModalBottomSheet<Map<String, dynamic>>(
              context: context,
              builder: (_) => VersionSheet(
                requestId: 'r1',
                load: (_) async => [
                  {'id': 'v2', 'n': 2, 'hasRecipe': false, 'createdAt': '2026-12-16T10:00:00Z'},
                  {'id': 'v1', 'n': 1, 'hasRecipe': true, 'note': 'מהמחשב'},
                ],
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('פתח'));
    await tester.pumpAndSettle();
    expect(find.text('הועלתה בלי הגדרות, אי אפשר לפתוח'), findsOneWidget);
    await tester.tap(find.textContaining('גרסה 2'));
    await tester.pumpAndSettle();
    expect(picked, isNull); // disabled
    await tester.tap(find.text('מהמחשב'));
    await tester.pumpAndSettle();
    expect(picked?['id'], 'v1');
  });
}
