import 'package:dughri/core.dart';
import 'package:dughri/main.dart';
import 'package:dughri/store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final calls = <MethodCall>[];

  Future<Store> open(WidgetTester tester) async {
    calls.clear();
    SharedPreferences.setMockInitialValues({});
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ps.dughri/phone'), (
      call,
    ) async {
      calls.add(call);
      return call.method == 'dial' ? 'called' : null;
    });
    tester.view.physicalSize = const Size(1080, 2160); // 360x720, a small phone
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final store = Store(await SharedPreferences.getInstance());
    await tester.pumpWidget(DughriApp(store: store));
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('starts empty, checks input, and dials only after review', (tester) async {
    final store = await open(tester);
    expect(store.people, isEmpty);
    expect(store.txs, isEmpty);

    await tester.tap(find.text('حوّل دغري'));
    await tester.pumpAndSettle();
    expect(find.textContaining('اكتب رقم محمول'), findsOneWidget);
    expect(calls, isEmpty);

    await tester.enterText(find.byType(TextField).at(0), '0590000001');
    await tester.enterText(find.byType(TextField).at(1), '50');
    await tester.tap(find.text('حوّل دغري'));
    await tester.pumpAndSettle();
    expect(find.text('راجع قبل ما تتصل'), findsOneWidget);
    expect(calls, isEmpty);

    await tester.ensureVisible(find.text('اتصل'));
    await tester.tap(find.text('اتصل'));
    await tester.pumpAndSettle();
    expect(calls.single.method, 'dial');
    expect(calls.single.arguments['code'], '*267#');
    expect(store.txs.single.status, TxStatus.pending);

    await tester.tap(find.text('وصلت، سجّلها'));
    await tester.pumpAndSettle();
    expect(store.txs.single.status, TxStatus.done);
    expect(calls.last.method, 'clear');
  });

  testWidgets('every tab builds', (tester) async {
    await open(tester);
    for (final tab in ['المستفيدين', 'السجل', 'الإعدادات', 'تحويل']) {
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }
  });

  testWidgets('a saved transfer survives a restart', (tester) async {
    final store = await open(tester);
    store.txs.add(Tx(id: 1, number: '0590000001', name: 'x', wallet: 'jawwal', amount: 5, status: TxStatus.done));
    store.commit();
    final again = Store(await SharedPreferences.getInstance());
    expect(again.txs.single.amount, 5);
    expect(again.codes['bop']!.code, '*267#');
  });

  test('an old install gets the official Jawwal Pay code, and typed codes stay', () async {
    SharedPreferences.setMockInitialValues({
      'dughri.v1':
          '{"codes":{"jawwal":{"code":"*268#","source":"news","confirmed":true},'
          '"palpay":{"code":"*123#","source":"user","confirmed":true}}}',
    });
    final store = Store(await SharedPreferences.getInstance());
    expect(store.codes['jawwal']!.code, '*110#');
    expect(store.codes['jawwal']!.source, CodeSource.official);
    expect(store.codes['palpay']!.code, '*123#');

    // Chosen after the update, so it is kept, still marked as unconfirmed.
    store.codes['jawwal'] = jawwalPayOoredoo;
    store.commit();
    final again = Store(await SharedPreferences.getInstance());
    expect(again.codes['jawwal']!.code, '*268#');
    expect(again.codes['jawwal']!.source, CodeSource.news);
  });

  testWidgets('the Jawwal Pay review shows its official code and SIM limit', (tester) async {
    final store = await open(tester);
    store.wallet = 'jawwal';
    store.commit();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '0590000001');
    await tester.enterText(find.byType(TextField).at(1), '50');
    await tester.tap(find.text('حوّل دغري'));
    await tester.pumpAndSettle();
    expect(find.text('*110#'), findsOneWidget);
    expect(find.text('هالخدمة لشرائح جوال بس.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wallet names show in full, even with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    expect(find.textContaining('محفظة'), findsNothing);
    final tabs = find.byType(SegmentedButton<String>);
    final label = find.descendant(of: tabs, matching: find.text('بنك فلسطين'));
    final box = tester.renderObject<RenderBox>(label);
    // Laid out at its full one-line width, and drawn inside the tabs.
    expect(box.size.width, greaterThanOrEqualTo(box.getMaxIntrinsicWidth(double.infinity) - .5));
    expect(tester.getRect(label).left, greaterThanOrEqualTo(tester.getRect(tabs).left));
    expect(tester.takeException(), isNull);
  });
}
