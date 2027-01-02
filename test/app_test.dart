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
    expect(find.textContaining('هالخدمة لشرائح جوال بس.'), findsOneWidget);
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

  testWidgets('PalPay pays a merchant with its own code, still marked unconfirmed', (tester) async {
    final store = await open(tester);
    expect(find.text('لتاجر'), findsNothing);
    await tester.tap(find.text('بال باي').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '0590000001');
    await tester.tap(find.text('لتاجر'));
    await tester.pumpAndSettle();
    expect(find.text('059 000 0001'), findsNothing); // the phone number is not reused as a merchant ID

    await tester.enterText(find.byType(TextField).at(0), '١٢٣٤٥٦');
    await tester.enterText(find.byType(TextField).at(1), '50');
    await tester.tap(find.text('حوّل دغري'));
    await tester.pumpAndSettle();
    expect(find.text('غير مؤكد، بدون مصدر رسمي'), findsOneWidget);
    await tester.ensureVisible(find.text('تأكدت من الكود، اتصل'));
    await tester.tap(find.text('تأكدت من الكود، اتصل'));
    await tester.pumpAndSettle();
    expect(calls.single.arguments['code'], '*370*2*123456*50#');
    expect(store.txs.single.merchant, isTrue);
    expect(store.codes['palpay_merchant']!.source, CodeSource.reported);
    expect(store.codes['palpay']!.confirmed, isFalse); // each code is confirmed on its own
    expect(tester.takeException(), isNull);
  });

  testWidgets('PalPay sends to a friend with the direct code', (tester) async {
    final store = await open(tester);
    store.wallet = 'palpay';
    store.commit();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '0590000001');
    await tester.enterText(find.byType(TextField).at(1), '50');
    await tester.tap(find.text('حوّل دغري'));
    await tester.pumpAndSettle();
    expect(find.text('*370*1*1*0590000001*50#'), findsOneWidget);
    expect(calls, isEmpty);
  });

  test('an install without a PalPay code gets one', () async {
    SharedPreferences.setMockInitialValues({
      'dughri.v1': '{"codesRev":2,"codes":{"palpay":{"code":"","source":"none","confirmed":false}}}',
    });
    final store = Store(await SharedPreferences.getInstance());
    expect(store.codes['palpay']!.code, defaultCodes['palpay']!.code);
    expect(store.codes['palpay']!.confirmed, isFalse);
  });

  testWidgets('a Jawwal Pay merchant payment never uses a direct friend code', (tester) async {
    final store = await open(tester);
    store.codes['jawwal'] = const CodeConfig('*110*1*1*{number}*{amount}#', CodeSource.user, true);
    store.wallet = 'jawwal';
    store.commit();
    await tester.pumpAndSettle();
    await tester.tap(find.text('لتاجر'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), '123456');
    await tester.enterText(find.byType(TextField).at(1), '50');
    await tester.tap(find.text('حوّل دغري'));
    await tester.pumpAndSettle();
    expect(find.text('*110#'), findsOneWidget);
    await tester.ensureVisible(find.text('خطوات الدفع على الشاشة'));
    await tester.tap(find.text('خطوات الدفع على الشاشة'));
    await tester.pumpAndSettle();
    expect(find.text('اختر 2، الدفع لتاجر'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Ooredoo code from Settings stays marked as unconfirmed', (tester) async {
    final store = await open(tester);
    await tester.tap(find.text('الإعدادات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('جوال باي لصديق'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('شريحة أوريدو'));
    await tester.tap(find.text('احفظ الكود'));
    await tester.pumpAndSettle();
    expect(store.codes['jawwal']!.code, '*268#');
    expect(store.codes['jawwal']!.source, CodeSource.news);
    expect(store.codes['jawwal']!.confirmed, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picking a person never changes the paying wallet by itself', (tester) async {
    final store = await open(tester);
    store.wallet = 'jawwal';
    store.people.add(Person(id: 1, name: 'سارة', number: '0560000002', wallet: 'palpay'));
    store.commit();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('المستفيدين')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(store.wallet, 'jawwal');
    await tester.tap(find.text('حوّل من بال باي'));
    await tester.pumpAndSettle();
    expect(store.wallet, 'palpay');
    expect(find.text('حوّل من بال باي'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a menu code copies the number, and a failed transfer keeps its details', (tester) async {
    final store = await open(tester);
    await tester.enterText(find.byType(TextField).at(0), '+970590000001');
    await tester.enterText(find.byType(TextField).at(1), '50');
    await tester.tap(find.text('حوّل دغري'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('اتصل'));
    await tester.tap(find.text('اتصل'));
    await tester.pumpAndSettle();
    expect(calls.single.arguments['number'], '0590000001');
    expect(calls.single.arguments['amount'], '50');
    await tester.tap(find.text('ما تمّت'));
    await tester.pumpAndSettle();
    expect(store.txs.single.status, TxStatus.failed);
    expect(find.text('059 000 0001'), findsOneWidget);
  });

  testWidgets('a missing SIM stops the transfer and says so', (tester) async {
    final store = await open(tester);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('ps.dughri/phone'), (
      call,
    ) async {
      if (call.method == 'dial') throw PlatformException(code: 'no_sim');
      return null;
    });
    await tester.tap(find.text('الشريحة: تلقائي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(store.sims['bop'], 2);
    await tester.enterText(find.byType(TextField).at(0), '0590000001');
    await tester.enterText(find.byType(TextField).at(1), '50');
    await tester.tap(find.text('حوّل دغري'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('اتصل'));
    await tester.tap(find.text('اتصل'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ما لقيت شريحة 2'), findsOneWidget);
    expect(store.txs, isEmpty);
    expect(find.text('059 000 0001'), findsOneWidget);
  });

  testWidgets('the log corrects, repeats and deletes a transfer', (tester) async {
    final store = await open(tester);
    store.txs.add(
      Tx(
        id: DateTime.now().millisecondsSinceEpoch,
        number: '123456',
        name: 'تاجر 123456',
        wallet: 'jawwal',
        amount: 35,
        status: TxStatus.done,
        merchant: true,
      ),
    );
    store.commit();
    Future<void> openTx() async {
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('السجل')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('تاجر 123456'), 100, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(find.text('تاجر 123456'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تاجر 123456'));
      await tester.pumpAndSettle();
    }

    await openTx();
    await tester.tap(find.text('ما تمّت').last);
    await tester.pumpAndSettle();
    expect(store.txs.single.status, TxStatus.failed);
    await tester.tap(find.text('حوّل كمان مرة'));
    await tester.pumpAndSettle();
    expect(store.wallet, 'jawwal');
    expect(find.text('إلى رقم التاجر'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, '123456');

    await openTx();
    await tester.tap(find.text('احذفها من السجل'));
    await tester.pumpAndSettle();
    expect(store.txs, hasLength(1));
    await tester.tap(find.text('اكبس كمان مرة للحذف'));
    await tester.pumpAndSettle();
    expect(store.txs, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the same number is not saved twice', (tester) async {
    final store = await open(tester);
    store.people.add(Person(id: 1, name: 'سارة', number: '0560000002', wallet: 'palpay'));
    store.commit();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('المستفيدين')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ضيف مستفيد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'الاسم'), 'سوسو');
    await tester.enterText(find.widgetWithText(TextField, 'الرقم'), '0560000002');
    await tester.tap(find.text('احفظ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('محفوظ عندك باسم'), findsOneWidget);
    expect(store.people, hasLength(1));
  });
}
