// Pure logic and models. No Flutter imports, so it is easy to test.

const walletIds = ['jawwal', 'palpay', 'bop'];
const walletNames = {'jawwal': 'جوال باي', 'palpay': 'بال باي', 'bop': 'بنك فلسطين'};

/// Wallets that can also pay a merchant, and the id of the code used for it. It is kept
/// apart from the friend code, so a merchant ID can never end up in a friend transfer.
const merchantCodeIds = {'jawwal': 'jawwal_merchant', 'palpay': 'palpay_merchant'};
const codeNames = {
  'jawwal': 'جوال باي لصديق',
  'jawwal_merchant': 'جوال باي لتاجر',
  'palpay': 'بال باي لصديق',
  'palpay_merchant': 'بال باي لتاجر',
  'bop': 'بنك فلسطين',
};

const monthNames = [
  'كانون الثاني',
  'شباط',
  'آذار',
  'نيسان',
  'أيار',
  'حزيران',
  'تموز',
  'آب',
  'أيلول',
  'تشرين الأول',
  'تشرين الثاني',
  'كانون الأول',
];

/// [reported] means passed on by people, with no page that publishes it.
enum CodeSource { official, news, reported, user, none }

/// A wallet's USSD entry code. It may hold {number} and {amount} placeholders
/// if the user knows a direct format. The wallet PIN is never part of it.
class CodeConfig {
  const CodeConfig(this.code, this.source, this.confirmed);
  final String code;
  final CodeSource source;
  final bool confirmed;

  Map<String, dynamic> toJson() => {'code': code, 'source': source.name, 'confirmed': confirmed};
  static CodeConfig fromJson(Map<String, dynamic> j) =>
      CodeConfig(j['code'] as String, CodeSource.values.byName(j['source'] as String), j['confirmed'] as bool);
}

const defaultCodes = {
  // jawwalpay.ps/item-1742116514 (short number service). Jawwal SIMs only.
  'jawwal': CodeConfig('*110#', CodeSource.official, true),
  'jawwal_merchant': CodeConfig('*110#', CodeSource.official, true),
  // felesteen.news/post/180446 (9 May 2026). Not confirmed on an official page.
  'palpay': CodeConfig('*370*1*1*{number}*{amount}#', CodeSource.news, false),
  // Supplied by the project owner (1 Jan 2027). No official page or news report found.
  'palpay_merchant': CodeConfig('*370*2*{number}*{amount}#', CodeSource.reported, false),
  // bankofpalestine.com, retail > electronic services > USSD.
  'bop': CodeConfig('*267#', CodeSource.official, true),
};

/// Reported by felesteen.news (30 Aug 2026) for Ooredoo SIMs. Not confirmed on an official page,
/// so it stays marked even when the user types it in.
const jawwalPayOoredoo = CodeConfig('*268#', CodeSource.news, false);

/// Official steps from the Jawwal Pay short number page. The option numbers (1 and 2)
/// were read from the live menu on a phone, 1 Jan 2027.
const jawwalMerchantSteps = [
  'أول مرة بس: أدخل رمز التحقق اللي بيوصلك (صالح ٢٠ دقيقة) ورمزك السري لتفعيل الخدمة',
  'اختر 2، الدفع لتاجر',
  'أدخل رقم التاجر',
  'أدخل المبلغ',
  'أدخل رمزك السري بشاشة الشبكة، والدفعة بتتنفذ مباشرة',
];
const jawwalSteps = [
  'أول مرة بس: أدخل رمز التحقق اللي بيوصلك (صالح ٢٠ دقيقة) ورمزك السري لتفعيل الخدمة',
  'اختر 1، التحويل لصديق',
  'أدخل رقم محفظة الصديق',
  'أدخل المبلغ',
  'أدخل رمزك السري بشاشة الشبكة، والحوالة بتتنفذ مباشرة',
];

/// Official iBURAQ steps from the Bank of Palestine USSD page.
const bopSteps = [
  'أدخل رمزك السري بشاشة الشبكة',
  'اكبس # للمزيد',
  'اكبس 5 لخدمة iBURAQ',
  'أدخل رقم الهاتف',
  'تأكد من الاسم الرباعي واكبس 1',
  'أدخل المبلغ',
  'اختر نوع الحساب',
  'أكّد الحوالة',
];

String latinDigits(String s) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final out = StringBuffer();
  for (final ch in s.split('')) {
    final a = arabic.indexOf(ch), p = persian.indexOf(ch);
    out.write(
      a >= 0
          ? '$a'
          : p >= 0
          ? '$p'
          : ch == '٫'
          ? '.'
          : ch,
    );
  }
  return out.toString();
}

/// Turns the ways a local mobile number is written (+970 59…, 97259…, 59…) into 059…
String cleanNumber(String raw) {
  final s = latinDigits(raw).replaceAll(RegExp(r'[^\d+]'), '');
  final mobile = RegExp(r'^(?:(?:\+|00)?97[02]0?)?(5[69]\d{7})$').firstMatch(s);
  return mobile != null ? '0${mobile.group(1)}' : s.replaceFirst(RegExp(r'^(\+|00)(970|972)'), '0');
}

bool isMobile(String n) => RegExp(r'^05[69]\d{7}$').hasMatch(n);

/// A merchant ID. Its official length is not published, so only its shape is checked.
String cleanMerchant(String raw) => latinDigits(raw).replaceAll(RegExp(r'[\s\-]'), '');
bool isMerchant(String n) => RegExp(r'^\d{3,12}$').hasMatch(n);

/// A name and number read from the phone. Stored only if the user saves it or transfers to it.
typedef Contact = ({String name, String number});

/// Keeps Palestinian mobile numbers only, each number once, in the phone's own order.
List<Contact> mobileContacts(Iterable<Contact> raw) {
  final seen = <String>{};
  return [
    for (final c in raw)
      if (cleanNumber(c.number) case final n when isMobile(n) && seen.add(n))
        (name: c.name.trim().isEmpty ? spacedNumber(n) : c.name.trim(), number: n),
  ];
}

/// Makes search forgiving: احمد finds أحمد, and case does not matter.
String foldName(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه');

String spacedNumber(String n) => n.length == 10 ? '${n.substring(0, 3)} ${n.substring(3, 6)} ${n.substring(6)}' : n;

double? parseAmount(String raw) {
  final s = latinDigits(raw).trim();
  if (!RegExp(r'^\d{1,6}(\.\d{1,2})?$').hasMatch(s)) return null;
  final v = double.parse(s);
  return v > 0 ? v : null;
}

String plainAmount(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
String money(double v) => '${plainAmount(v)} ₪';

/// Picks a mobile number, and a shekel amount if present, out of a pasted message.
({String number, double? amount})? parseMessage(String text) {
  final t = latinDigits(text);
  final m = RegExp(r'(?<!\d)(?:\+97[02]|0097[02]|0)5[69](?:[ \-]?\d){7}(?!\d)').firstMatch(t);
  if (m == null) return null;
  final number = cleanNumber(m.group(0)!);
  if (!isMobile(number)) return null;
  final a = RegExp(r'(\d+(?:\.\d{1,2})?)\s*(?:₪|شيكل|شيقل)').firstMatch(t);
  return (number: number, amount: a == null ? null : parseAmount(a.group(1)!));
}

bool isValidTemplate(String template) {
  final s = template.replaceAll('{number}', '0').replaceAll('{amount}', '0');
  return RegExp(r'^[*#][\d*#]{0,38}#$').hasMatch(s);
}

/// Returns the string to dial, or null if it cannot be built safely.
String? buildDial(String template, String number, double amount, {bool merchant = false}) {
  if (!isValidTemplate(template) || !(merchant ? isMerchant(number) : isMobile(number))) return null;
  // USSD cannot carry a decimal point.
  if (template.contains('{amount}') && amount != amount.roundToDouble()) return null;
  return template.replaceAll('{number}', number).replaceAll('{amount}', plainAmount(amount));
}

String encodeQr(String wallet, String number, double? amount) => Uri(
  scheme: 'dughri',
  host: 'pay',
  queryParameters: {'w': wallet, 'n': number, if (amount != null) 'a': plainAmount(amount)},
).toString();

/// Accepts only a Dughri code or a bare mobile number. Anything else is rejected,
/// so a QR code can never hand the app something to dial.
({String? wallet, String number, double? amount})? decodeQr(String data) {
  final bare = cleanNumber(data);
  if (RegExp(r'^[\d+ \-]+$').hasMatch(data.trim()) && isMobile(bare)) {
    return (wallet: null, number: bare, amount: null);
  }
  final u = Uri.tryParse(data.trim());
  if (u == null || u.scheme != 'dughri' || u.host != 'pay') return null;
  final n = cleanNumber(u.queryParameters['n'] ?? '');
  if (!isMobile(n)) return null;
  final w = u.queryParameters['w'];
  final a = u.queryParameters['a'];
  return (wallet: walletIds.contains(w) ? w : null, number: n, amount: a == null ? null : parseAmount(a));
}

class Person {
  Person({required this.id, required this.name, required this.number, required this.wallet});
  final int id;
  String name, number, wallet;
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'number': number, 'wallet': wallet};
  static Person fromJson(Map<String, dynamic> j) =>
      Person(id: j['id'], name: j['name'], number: j['number'], wallet: j['wallet']);
}

enum TxStatus { pending, done, failed }

class Tx {
  Tx({
    required this.id,
    required this.number,
    required this.name,
    required this.wallet,
    required this.amount,
    this.status = TxStatus.pending,
    this.merchant = false,
  });

  /// Creation time in milliseconds, also the identity.
  final int id;
  final String number, name, wallet;
  final double amount;
  TxStatus status;

  /// True if [number] is a merchant ID, not a phone number.
  final bool merchant;
  DateTime get date => DateTime.fromMillisecondsSinceEpoch(id);
  Map<String, dynamic> toJson() => {
    'id': id,
    'number': number,
    'name': name,
    'wallet': wallet,
    'amount': amount,
    'status': status.name,
    if (merchant) 'merchant': true,
  };
  static Tx fromJson(Map<String, dynamic> j) => Tx(
    id: j['id'],
    number: j['number'],
    name: j['name'],
    wallet: j['wallet'],
    amount: (j['amount'] as num).toDouble(),
    status: TxStatus.values.byName(j['status']),
    merchant: j['merchant'] ?? false,
  );
}

class MonthStats {
  MonthStats(Iterable<Tx> all, DateTime month)
    : txs = all.where((t) => t.date.year == month.year && t.date.month == month.month).toList() {
    for (final t in txs.where((t) => t.status == TxStatus.done)) {
      total += t.amount;
      count++;
      perDay[t.date.day - 1] += t.amount;
      perWallet[t.wallet] = (perWallet[t.wallet] ?? 0) + t.amount;
    }
  }
  final List<Tx> txs;
  double total = 0;
  int count = 0;
  final perDay = List<double>.filled(31, 0);
  final perWallet = <String, double>{};
}
