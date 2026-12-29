import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../brand.dart';
import '../core.dart';
import '../store.dart';

class QrScreen extends StatefulWidget {
  const QrScreen({super.key, required this.store, required this.onRead});
  final Store store;
  final void Function(String number, {String? wallet, double? amount}) onRead;
  @override
  State<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends State<QrScreen> {
  bool _mine = false, _done = false, _rejected = false;
  late final _number = TextEditingController(text: widget.store.myNumber);
  final _amount = TextEditingController();

  @override
  void dispose() {
    _number.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _detect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final data = decodeQr(b.rawValue ?? '');
      if (data != null) {
        _done = true;
        widget.onRead(data.number, wallet: data.wallet, amount: data.amount);
        return;
      }
    }
    if (!_rejected) setState(() => _rejected = true);
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
    children: [
      SegmentedButton<bool>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: false, label: Text('امسح كود')),
          ButtonSegment(value: true, label: Text('كودي للاستقبال')),
        ],
        selected: {_mine},
        onSelectionChanged: (s) => setState(() => _mine = s.first),
      ),
      const SizedBox(height: 16),
      if (!_mine) ..._scan(context) else ..._show(context),
    ],
  );

  List<Widget> _scan(BuildContext context) => [
    ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: AspectRatio(
        aspectRatio: 1,
        child: MobileScanner(
          onDetect: _detect,
          errorBuilder: (c, error) => const ColoredBox(
            color: Brand.ink,
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Text(
                  'الكاميرا مش متاحة. اسمح لدغري يستعملها من إعدادات التلفون.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    const SizedBox(height: 12),
    Text(
      _rejected ? 'هالكود مش لتحويل. دغري بيقرأ أكواده وأرقام المحمول بس.' : 'وجّه الكاميرا على كود المستلم.',
      textAlign: TextAlign.center,
    ),
  ];

  List<Widget> _show(BuildContext context) {
    final number = cleanNumber(_number.text);
    final amount = parseAmount(_amount.text);
    final wallet = widget.store.wallet;
    return [
      if (isMobile(number))
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(30)),
          child: Column(
            children: [
              QrImageView(data: encodeQr(wallet, number, amount), size: 230, backgroundColor: Colors.white),
              Text(
                amount == null
                    ? 'حوّلي على ${walletNames[wallet]}'
                    : 'ادفعلي ${money(amount)} على ${walletNames[wallet]}',
                style: const TextStyle(color: Brand.ink, fontWeight: FontWeight.w800),
              ),
            ],
          ),
        )
      else
        const Padding(
          padding: EdgeInsets.all(20),
          child: Text('اكتب رقم محفظتك ليظهر الكود.', textAlign: TextAlign.center),
        ),
      const SizedBox(height: 14),
      TextField(
        controller: _number,
        keyboardType: TextInputType.phone,
        textDirection: TextDirection.ltr,
        decoration: const InputDecoration(labelText: 'رقم محفظتك'),
        onChanged: (v) {
          final n = cleanNumber(v);
          if (isMobile(n)) {
            widget.store.myNumber = n;
            widget.store.commit();
          }
          setState(() {});
        },
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _amount,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textDirection: TextDirection.ltr,
        inputFormatters: [LengthLimitingTextInputFormatter(9)],
        decoration: const InputDecoration(labelText: 'مبلغ محدد (اختياري)'),
        onChanged: (_) => setState(() {}),
      ),
    ];
  }
}
