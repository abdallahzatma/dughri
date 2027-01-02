import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../brand.dart';
import '../core.dart';
import '../phone.dart';
import '../store.dart';
import 'settings.dart';

class SendScreen extends StatefulWidget {
  const SendScreen({
    super.key,
    required this.store,
    required this.number,
    required this.amount,
    required this.merchant,
    required this.scanned,
    required this.onPeople,
  });
  final Store store;
  final TextEditingController number, amount;

  /// Whether the number is a merchant ID. Counts only for wallets in [merchantCodeIds].
  final ValueNotifier<bool> merchant;

  /// The wallet a QR code named for its number, if one was read.
  final ({String number, String wallet})? scanned;
  final VoidCallback onPeople;
  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> with SingleTickerProviderStateMixin {
  /// The coin that runs down the line just before the call.
  late final _coin = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  final _amountFocus = FocusNode();
  String? _error;
  bool _busy = false;

  Store get store => widget.store;

  @override
  void dispose() {
    _coin.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  bool get _merchant => widget.merchant.value && merchantCodeIds.containsKey(store.wallet);

  /// A merchant ID and a phone number are never interchangeable, so switching empties the field.
  void _setMerchant(bool on) {
    if (on == widget.merchant.value) return;
    widget.merchant.value = on;
    widget.number.clear();
  }

  void _say(String? error) => setState(() => _error = error);

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    final found = parseMessage(text);
    if (!mounted) return;
    if (found == null) return _say('انسخ الرسالة اللي فيها الرقم، وبعدين اكبس هون.');
    widget.number.text = spacedNumber(found.number);
    if (found.amount != null) widget.amount.text = plainAmount(found.amount!);
    _say(null);
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    final merchant = _merchant;
    final number = merchant ? cleanMerchant(widget.number.text) : cleanNumber(widget.number.text);
    final amount = parseAmount(widget.amount.text);
    if (merchant && !isMerchant(number)) return _say('اكتب رقم التاجر، أرقام بس.');
    if (!merchant && !isMobile(number)) return _say('اكتب رقم محمول من 10 خانات يبدأ بـ 059 أو 056.');
    if (amount == null) {
      return _say(widget.amount.text.trim().isEmpty ? 'اكتب المبلغ.' : 'اكتب المبلغ أرقام بس، مثل 50 أو 12.5.');
    }
    _say(null);

    final wallet = store.wallet;
    final codeId = merchant ? merchantCodeIds[wallet]! : wallet;
    var config = store.codes[codeId]!;
    if (config.code.isEmpty) {
      await editCode(context, store, codeId);
      config = store.codes[codeId]!;
      if (config.code.isEmpty) return;
    }
    final code = buildDial(config.code, number, amount, merchant: merchant);
    if (code == null) return _say('كودك ما بيقبل كسور. اكتب مبلغ صحيح.');
    if (!mounted) return;

    var name = store.nameOf(number) ?? spacedNumber(number);
    if (merchant) name = 'تاجر $number';
    final go = await showPanelSheet<bool>(
      context,
      (c) => _Review(
        store: store,
        wallet: wallet,
        name: name,
        number: number,
        amount: amount,
        code: code,
        config: config,
        merchant: merchant,
      ),
    );
    if (go != true || !mounted) return;

    if (!config.confirmed) {
      store.codes[codeId] = CodeConfig(config.code, config.source, true);
      store.commit();
    }
    setState(() => _busy = true);
    if (!MediaQuery.of(context).disableAnimations) await _coin.forward(from: 0);

    final tx = Tx(
      id: DateTime.now().millisecondsSinceEpoch,
      number: number,
      name: name,
      wallet: wallet,
      amount: amount,
      merchant: merchant,
    );
    try {
      // Saved as waiting before the call, so it is not lost if Android closes the app.
      store.txs.insert(0, tx);
      store.commit();
      await Phone.dial(
        code,
        sim: store.sims[wallet]!,
        title: merchant ? 'رقم التاجر $number' : 'الرقم ${spacedNumber(number)}',
        text: 'المبلغ ${money(amount)}',
        number: config.code.contains('{number}') ? null : number,
        amount: config.code.contains('{amount}') ? null : plainAmount(amount),
      );
      // Ask right away: the question waits under the network's screen until it closes.
      if (mounted) {
        final status = await askResult(context, store, tx);
        // After a failure the details stay, ready for another try.
        if (status != TxStatus.failed && mounted) {
          widget.number.clear();
          widget.amount.clear();
        }
        await Phone.clearReminder();
      }
    } on PlatformException catch (e) {
      store.txs.remove(tx);
      store.commit();
      if (!mounted) return;
      final sim = store.sims[wallet]!;
      _say(switch (e.code) {
        'no_sim' => 'ما لقيت شريحة $sim على التلفون، فما اتصلت. غيّر الشريحة من خانة «من».',
        'sim_permission' => 'اسمح لدغري بصلاحية «الهاتف» ليتصل من شريحة $sim، أو خلّي الشريحة تلقائي من خانة «من».',
        _ => 'ما قدرت أفتح الاتصال على هالجهاز.',
      });
    } finally {
      if (mounted) {
        _coin.reset();
        setState(() => _busy = false);
      }
    }
  }

  /// Who the number belongs to. If their wallet differs from the one paying, it says so and
  /// offers to switch: the wallet the money leaves from never changes by itself.
  Widget _recipient(String number) {
    final t = context.tones;
    final name = store.nameOf(number);
    final scanned = widget.scanned;
    final theirs = scanned?.number == number ? scanned!.wallet : store.personByNumber(number)?.wallet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (name != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              name,
              style: TextStyle(color: t.ok, fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ),
        if (theirs != null && theirs != store.wallet)
          Container(
            margin: const EdgeInsets.only(top: 6),
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 0),
            decoration: BoxDecoration(color: t.warnBg, borderRadius: BorderRadius.circular(14)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'المستلم على ${walletNames[theirs]}، وإنت بتحوّل من ${walletNames[store.wallet]}.',
                  style: TextStyle(color: t.warn, fontSize: 13),
                ),
                TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: t.warn),
                  onPressed: () {
                    store.wallet = theirs;
                    store.commit();
                  },
                  child: Text('حوّل من ${walletNames[theirs]}'),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final sim = store.sims[store.wallet]!;
    // The action stays pinned under the thumb; only the details scroll.
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
            children: [
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: [for (final w in walletIds) ButtonSegment(value: w, label: WalletLabel(w))],
                selected: {store.wallet},
                onSelectionChanged: (s) {
                  store.wallet = s.first;
                  _setMerchant(false);
                  _say(null);
                  store.commit();
                },
                style: SegmentedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
              ),
              const SizedBox(height: 10),
              if (merchantCodeIds.containsKey(store.wallet)) ...[
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('لصديق')),
                    ButtonSegment(value: true, label: Text('لتاجر')),
                  ],
                  selected: {_merchant},
                  onSelectionChanged: (s) {
                    _setMerchant(s.first);
                    _say(null);
                  },
                  // Quieter than the wallet above it: this is the second choice.
                  style: SegmentedButton.styleFrom(
                    selectedBackgroundColor: t.surface2,
                    selectedForegroundColor: t.accent,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              Panel(
                padding: const EdgeInsets.fromLTRB(14, 18, 14, 14),
                child: Stack(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Stop(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('من', style: TextStyle(color: t.muted, fontSize: 13)),
                              Text(
                                walletNames[store.wallet]!,
                                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                              ),
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => pickSim(context, store, store.wallet),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.sim_card_outlined, size: 18, color: t.accent),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          sim == 0 ? 'الشريحة: تلقائي' : 'الشريحة: $sim',
                                          style: TextStyle(color: t.accent, fontSize: 13, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                      Icon(Icons.expand_more_rounded, size: 18, color: t.accent),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _Stop(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _merchant ? 'إلى رقم التاجر' : 'إلى رقم',
                                style: TextStyle(color: t.muted, fontSize: 13),
                              ),
                              TextField(
                                controller: widget.number,
                                keyboardType: TextInputType.phone,
                                inputFormatters: [if (!_merchant) const _SpacedNumber()],
                                textDirection: TextDirection.ltr,
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                                decoration: InputDecoration(
                                  hintText: _merchant ? '123456' : '059 000 0000',
                                  hintTextDirection: TextDirection.ltr,
                                  filled: false,
                                  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: t.line, width: 2)),
                                  border: const UnderlineInputBorder(),
                                ),
                                onChanged: (_) => _say(null),
                              ),
                              if (_merchant)
                                Text(
                                  'الرقم الخاص بالمحل (Merchant ID)، مش رقم جوال صاحبه.',
                                  style: TextStyle(color: t.muted, fontSize: 13),
                                )
                              else ...[
                                ValueListenableBuilder(
                                  valueListenable: widget.number,
                                  builder: (c, v, _) => _recipient(cleanNumber(v.text)),
                                ),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      label: const Text('المستفيدين'),
                                      onPressed: widget.onPeople,
                                    ),
                                    ActionChip(
                                      visualDensity: VisualDensity.compact,
                                      label: const Text('التقط من رسالة'),
                                      onPressed: _paste,
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                        _Stop(
                          last: true,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('المبلغ', style: TextStyle(color: t.muted, fontSize: 13)),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _amountFocus.requestFocus,
                                child: Row(
                                  children: [
                                    // As wide as the amount, so the sign stays beside it.
                                    Flexible(
                                      child: IntrinsicWidth(
                                        child: TextField(
                                          controller: widget.amount,
                                          focusNode: _amountFocus,
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          textDirection: TextDirection.ltr,
                                          textAlign: TextAlign.right,
                                          inputFormatters: [LengthLimitingTextInputFormatter(9)],
                                          style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800),
                                          decoration: const InputDecoration(
                                            hintText: '0',
                                            filled: false,
                                            border: InputBorder.none,
                                            enabledBorder: InputBorder.none,
                                          ),
                                          onChanged: (_) => _say(null),
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: Text('₪', style: TextStyle(fontSize: 28, color: t.muted)),
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                children: [
                                  for (final a in const [10, 20, 50, 100])
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 3),
                                        child: OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            padding: EdgeInsets.zero,
                                            foregroundColor: t.text,
                                            backgroundColor: t.surface2,
                                            side: BorderSide.none,
                                          ),
                                          onPressed: () {
                                            widget.amount.text = '$a';
                                            _say(null);
                                          },
                                          child: Text('$a ₪', maxLines: 1),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    PositionedDirectional(
                      start: 1,
                      top: 2,
                      bottom: 0,
                      width: 20,
                      child: IgnorePointer(
                        child: AnimatedBuilder(
                          animation: _coin,
                          builder: (c, _) => !_coin.isAnimating
                              ? const SizedBox.shrink()
                              : Align(
                                  alignment: Alignment(0, Curves.easeInOut.transform(_coin.value) * 2 - 1),
                                  child: const CircleAvatar(radius: 10, backgroundColor: Brand.saffron),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (store.people.isNotEmpty && !_merchant) ...[
                const Heading('من المستفيدين'),
                SizedBox(
                  height: 92,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final p in store.people.take(8))
                        InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () {
                            widget.number.text = spacedNumber(p.number);
                            _say(null);
                          },
                          child: SizedBox(
                            width: 76,
                            child: Column(
                              children: [
                                Avatar(p.name, size: 54),
                                const SizedBox(height: 4),
                                Text(
                                  p.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: t.bad, fontSize: 13),
                  ),
                ),
              BigButton('حوّل دغري', onPressed: _busy ? null : _send),
            ],
          ),
        ),
      ],
    );
  }
}

/// Groups a phone number while it is typed, and tidies a pasted one.
class _SpacedNumber extends TextInputFormatter {
  const _SpacedNumber();
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue now) {
    final n = cleanNumber(now.text);
    // Leave edits in the middle alone, so the cursor never jumps.
    if (now.selection.end != now.text.length || !RegExp(r'^\d{1,10}$').hasMatch(n)) return now;
    final text = [
      n.substring(0, n.length.clamp(0, 3)),
      if (n.length > 3) n.substring(3, n.length.clamp(3, 6)),
      if (n.length > 6) n.substring(6),
    ].join(' ');
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// One stop on the straight line: a ring, and the line down to the next one.
class _Stop extends StatelessWidget {
  const _Stop({required this.child, this.last = false});
  final Widget child;
  final bool last;
  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    return Stack(
      children: [
        if (!last) PositionedDirectional(start: 9.5, top: 18, bottom: 0, width: 3, child: ColoredBox(color: t.accent)),
        PositionedDirectional(
          start: 4,
          top: 4,
          child: Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: t.surface,
              border: Border.all(color: t.accent, width: 3),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsetsDirectional.only(start: 32, bottom: last ? 0 : 16),
          child: child,
        ),
      ],
    );
  }
}

class _Review extends StatelessWidget {
  const _Review({
    required this.store,
    required this.wallet,
    required this.name,
    required this.number,
    required this.amount,
    required this.code,
    required this.config,
    required this.merchant,
  });
  final Store store;
  final String wallet, name, number, code;
  final double amount;
  final CodeConfig config;
  final bool merchant;

  Widget _line(BuildContext c, String label, String value, {bool ltr = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      children: [
        Text(label, style: TextStyle(color: c.tones.muted)),
        const Spacer(),
        ltr
            ? Ltr(value, style: const TextStyle(fontWeight: FontWeight.w700))
            : Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final sim = store.sims[wallet]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('راجع قبل ما تتصل', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        _line(context, 'إلى', name),
        _line(context, merchant ? 'رقم التاجر' : 'الرقم', merchant ? number : spacedNumber(number), ltr: true),
        _line(context, 'المبلغ', money(amount)),
        _line(context, 'من', sim == 0 ? walletNames[wallet]! : '${walletNames[wallet]}، شريحة $sim'),
        const SizedBox(height: 8),
        Panel(
          child: Column(
            children: [
              const Text('رح يتصل التلفون على'),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Ltr(code, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              ),
              SourceBadge(config.source),
            ],
          ),
        ),
        if (!config.confirmed)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: t.warnBg, borderRadius: BorderRadius.circular(14)),
            child: Text(
              'هالكود مش مؤكد. تأكد منه مع ${walletNames[wallet]} قبل أول استعمال.',
              style: TextStyle(color: t.warn, fontSize: 13),
            ),
          ),
        if (wallet == 'bop' && config.source == CodeSource.official)
          ExpansionTile(
            title: const Text('خطوات iBURAQ على الشاشة', style: TextStyle(fontSize: 14)),
            children: [
              for (var i = 0; i < bopSteps.length; i++)
                ListTile(dense: true, leading: Text('${i + 1}'), title: Text(bopSteps[i])),
            ],
          ),
        if (wallet == 'jawwal' && config.source == CodeSource.official) ...[
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text(
              'هالخدمة لشرائح جوال بس. راجع الرقم منيح، الشبكة ممكن ما تعرض اسم المستلم.',
              style: TextStyle(fontSize: 13),
            ),
          ),
          ExpansionTile(
            title: Text(
              merchant ? 'خطوات الدفع على الشاشة' : 'خطوات التحويل على الشاشة',
              style: TextStyle(fontSize: 14),
            ),
            children: [
              for (final (i, s) in (merchant ? jawwalMerchantSteps : jawwalSteps).indexed)
                ListTile(dense: true, leading: Text('${i + 1}'), title: Text(s)),
            ],
          ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            config.code.contains('{number}') ? 'الرقم والمبلغ جوّا الكود. رمزك السري بتكتبه بشاشة الشبكة بس.' : 'الرقم بينتسخ لحاله، فالصقه بشاشة الشبكة. وبالإشعار زر لنسخ المبلغ. رمزك السري بتكتبه بشاشة الشبكة بس.',
            style: const TextStyle(fontSize: 13),
          ),
        ),
        BigButton(config.confirmed ? 'اتصل' : 'تأكدت من الكود، اتصل', onPressed: () => Navigator.pop(context, true)),
        BigButton('ارجع عدّل', quiet: true, onPressed: () => Navigator.pop(context, false)),
      ],
    );
  }
}

/// The network's answer cannot be read by the app, so it asks.
Future<TxStatus?> askResult(BuildContext context, Store store, Tx tx) async {
  final status = await showPanelSheet<TxStatus>(
    context,
    (c) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('وصلتك رسالة التأكيد؟', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('${money(tx.amount)} إلى ${tx.name}. المحفظة هي اللي بتأكد، ودغري بيسجل اللي بتحكيله.'),
        BigButton('وصلت، سجّلها', onPressed: () => Navigator.pop(c, TxStatus.done)),
        BigButton('ما تمّت', quiet: true, onPressed: () => Navigator.pop(c, TxStatus.failed)),
      ],
    ),
  );
  if (status == null) return null; // stays "waiting" in the log
  tx.status = status;
  store.commit();
  return status;
}
