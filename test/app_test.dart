import 'package:dughri/core.dart';
import 'package:dughri/main.dart';
import 'package:dughri/store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final calls = <MethodCall>[];
  var allowContacts = false;

  Future<Store> open(WidgetTester tester) async {
    calls.clear();
    allowContacts = false;
    SharedPreferences.setMockInitialValues({});
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ps.dughri/phone'), (
      call,
    ) async {
      if (call.method == 'contacts') {
        return allowContacts
            ? [
                {'name': 'أحمد', 'number': '+970 59-000-0001'},
                {'name': 'سارة', 'number': '0560000002'},
                {'name': 'أرضي', 'number': '082800000'},
              ]
            : null;
      }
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

  testWidgets('phone names show after permission, fill the transfer, and are never saved', (tester) async {
    final store = await open(tester);
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('المستفيدين')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('اقرأ الأسماء من التلفون'));
    await tester.pumpAndSettle();
    expect(find.textContaining('مش مسموح'), findsOneWidget);
    await tester.tap(find.text('افتح إعدادات التلفون'));
    expect(calls.single.method, 'appSettings');

    allowContacts = true;
    await tester.tap(find.text('اقرأ الأسماء من التلفون'));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsOneWidget);
    expect(find.text('أرضي'), findsNothing);

    await tester.enterText(find.byType(TextField), 'احمد');
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsNothing);

    final wallet = store.wallet;
    await tester.tap(find.text('أحمد'));
    await tester.pumpAndSettle();
    expect(find.text('059 000 0001'), findsOneWidget);
    expect(find.text('أحمد'), findsOneWidget); // named on the transfer screen
    expect(store.wallet, wallet);

    store.commit();
    expect(store.people, isEmpty);
    expect((await SharedPreferences.getInstance()).getString('dughri.v1'), isNot(contains('أحمد')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a phone name can be saved with its wallet', (tester) async {
    final store = await open(tester);
    allowContacts = true;
    await store.loadContacts();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('المستفيدين')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('احفظه بالمستفيدين').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('جوال باي'));
    await tester.tap(find.text('احفظ'));
    await tester.pumpAndSettle();
    expect((store.people.single.name, store.people.single.wallet), ('أحمد', 'jawwal'));
    expect(find.text('أحمد'), findsOneWidget); // not listed twice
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
}
