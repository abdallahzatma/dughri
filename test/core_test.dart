import 'package:dughri/core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('numbers are cleaned from Arabic digits and country codes', () {
    expect(cleanNumber('+970 59-000-0001'), '0590000001');
    expect(cleanNumber('٠٥٩٠٠٠٠٠٠١'), '0590000001');
    expect(cleanNumber('00972560000003'), '0560000003');
    for (final raw in ['970590000001', '590000001', '+9700590000001']) {
      expect(cleanNumber(raw), '0590000001');
    }
    expect(isMobile('0590000001'), isTrue);
    expect(isMobile('059000000'), isFalse);
  });

  test('phone names keep local mobile numbers, each once', () {
    final list = mobileContacts([
      (name: ' أحمد ', number: '+970 59-000-0001'),
      (name: 'أحمد شغل', number: '0590000001'),
      (name: 'أرضي', number: '082800000'),
      (name: '', number: '0560000003'),
    ]);
    expect(list, [(name: 'أحمد', number: '0590000001'), (name: '056 000 0003', number: '0560000003')]);
    expect(foldName('أحمد'), foldName('احمد'));
    expect(foldName('فاطِمة'), foldName('فاطمه'));
  });

  test('a pasted message gives the number and the shekel amount', () {
    final m = parseMessage('حوّلي ٥٠ شيكل على 0590000001 الله يخليك')!;
    expect(m.number, '0590000001');
    expect(m.amount, 50);
    expect(parseMessage('رقم الطلب 12345678901234'), isNull);
    expect(parseMessage('059000000123'), isNull);
  });

  test('amounts', () {
    expect(parseAmount('12.5'), 12.5);
    expect(parseAmount('0'), isNull);
    expect(parseAmount('-4'), isNull);
    expect(parseAmount('1e5'), isNull);
    expect(money(50), '50 ₪');
  });

  test('only USSD strings can be dialed', () {
    expect(buildDial('*267#', '0590000001', 50), '*267#');
    expect(buildDial('*000*{number}*{amount}#', '0590000001', 50), '*000*0590000001*50#');
    expect(buildDial('*000*{amount}#', '0590000001', 12.5), isNull);
    expect(buildDial('0599999999', '0590000001', 50), isNull);
    expect(buildDial('*1;99#', '0590000001', 50), isNull);
    expect(buildDial('', '0590000001', 50), isNull);
  });

  test('QR codes round-trip and foreign ones are refused', () {
    final d = decodeQr(encodeQr('bop', '0590000001', 35))!;
    expect((d.wallet, d.number, d.amount), ('bop', '0590000001', 35.0));
    expect(decodeQr('0590000001')!.number, '0590000001');
    expect(decodeQr('tel:*267%23'), isNull);
    expect(decodeQr('https://example.com/?n=0590000001'), isNull);
    expect(decodeQr('call me 0590000001'), isNull);
  });

  test('month totals count confirmed transfers only', () {
    Tx tx(int day, double amount, TxStatus s) => Tx(
      id: DateTime(2026, 12, day).millisecondsSinceEpoch,
      number: '0590000001',
      name: 'x',
      wallet: 'bop',
      amount: amount,
      status: s,
    );
    final m = MonthStats([
      tx(1, 10, TxStatus.done),
      tx(2, 20, TxStatus.failed),
      tx(3, 30, TxStatus.pending),
      tx(31, 5, TxStatus.done),
    ], DateTime(2026, 12));
    expect((m.total, m.count, m.txs.length, m.perDay[30]), (15.0, 2, 4, 5.0));
  });
}
