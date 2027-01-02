import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../brand.dart';
import '../core.dart';
import '../phone.dart';
import '../store.dart';

class SourceBadge extends StatelessWidget {
  const SourceBadge(this.source, {super.key});
  final CodeSource source;
  @override
  Widget build(BuildContext context) {
    final t = context.tones;
    final (label, warn) = switch (source) {
      CodeSource.official => ('من الموقع الرسمي', false),
      CodeSource.news => ('من خبر صحفي، غير مؤكد', true),
      CodeSource.reported => ('غير مؤكد، بدون مصدر رسمي', true),
      CodeSource.user => ('إنت كتبته', false),
      CodeSource.none => ('ما لقيت كود منشور', true),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: warn ? t.warnBg : t.surface2, borderRadius: BorderRadius.circular(8)),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: warn ? t.warn : t.text),
      ),
    );
  }
}

Future<void> editCode(BuildContext context, Store store, String wallet) =>
    showPanelSheet<void>(context, (c) => _CodeForm(store: store, wallet: wallet));

class _CodeForm extends StatefulWidget {
  const _CodeForm({required this.store, required this.wallet});
  final Store store;
  final String wallet;
  @override
  State<_CodeForm> createState() => _CodeFormState();
}

class _CodeFormState extends State<_CodeForm> {
  late final _code = TextEditingController(text: widget.store.codes[widget.wallet]!.code);
  late final _jawwal = widget.wallet.startsWith('jawwal');
  String? _error;

  void _insert(String placeholder) {
    final s = _code.selection;
    final at = s.isValid ? s : TextSelection.collapsed(offset: _code.text.length);
    _code.value = TextEditingValue(
      text: _code.text.replaceRange(at.start, at.end, placeholder),
      selection: TextSelection.collapsed(offset: at.start + placeholder.length),
    );
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _save() {
    final v = latinDigits(_code.text).trim();
    if (v.isNotEmpty && !isValidTemplate(v)) return setState(() => _error = 'الكود بيبدأ بـ * أو # وبينتهي بـ #.');
    final d = defaultCodes[widget.wallet]!;
    widget.store.codes[widget.wallet] = v.isEmpty
        ? const CodeConfig('', CodeSource.none, false)
        : v == d.code
        ? d
        : _jawwal && v == jawwalPayOoredoo.code
        ? jawwalPayOoredoo
        : CodeConfig(v, CodeSource.user, true);
    widget.store.commit();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('كود ${codeNames[widget.wallet]}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      TextField(
        controller: _code,
        textDirection: TextDirection.ltr,
        keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: 'الكود'),
      ),
      const SizedBox(height: 8),
      const Text(
        'إذا بتعرف كود مباشر، استعمل الزرين لتحط مكان الرقم والمبلغ. لا تحط رمزك السري أبدًا.',
        style: TextStyle(fontSize: 13),
      ),
      const SizedBox(height: 8),
      // The number pad has no braces, so the placeholders get buttons.
      Wrap(
        spacing: 8,
        children: [
          ActionChip(label: const Text('حط مكان الرقم'), onPressed: () => _insert('{number}')),
          ActionChip(label: const Text('حط مكان المبلغ'), onPressed: () => _insert('{amount}')),
        ],
      ),
      if (_jawwal) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              label: const Text('شريحة جوال \u2066*110#\u2069'),
              onPressed: () => _code.text = defaultCodes['jawwal']!.code,
            ),
            ActionChip(
              label: const Text('شريحة أوريدو \u2066*268#\u2069'),
              onPressed: () => _code.text = jawwalPayOoredoo.code,
            ),
          ],
        ),
        const Text('كود جوال رسمي. كود أوريدو من خبر صحفي، وغير مؤكد.', style: TextStyle(fontSize: 13)),
      ],
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_error!, style: TextStyle(color: context.tones.bad)),
        ),
      BigButton('احفظ الكود', onPressed: _save),
    ],
  );
}

class SimChoice extends StatelessWidget {
  const SimChoice({super.key, required this.store, required this.wallet, this.onPicked});
  final Store store;
  final String wallet;
  final VoidCallback? onPicked;
  @override
  Widget build(BuildContext context) => SegmentedButton<int>(
    showSelectedIcon: false,
    segments: const [
      ButtonSegment(value: 0, label: Text('تلقائي')),
      ButtonSegment(value: 1, label: Text('1')),
      ButtonSegment(value: 2, label: Text('2')),
    ],
    selected: {store.sims[wallet]!},
    onSelectionChanged: (s) {
      store.sims[wallet] = s.first;
      store.commit();
      onPicked?.call();
    },
  );
}

Future<void> pickSim(BuildContext context, Store store, String wallet) => showPanelSheet<void>(
  context,
  (c) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('شريحة ${walletNames[wallet]}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      const Text('اختار الشريحة المربوطة بالمحفظة. «تلقائي» يعني التلفون بيختار أو بيسألك.'),
      const SizedBox(height: 14),
      SimChoice(store: store, wallet: wallet, onPicked: () => Navigator.pop(c)),
    ],
  ),
);

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});
  final Store store;

  Future<void> _setLock(BuildContext context, bool on) async {
    var ok = false;
    try {
      // Asked both ways, so a passer-by cannot switch the lock off.
      ok = await LocalAuthentication().authenticate(localizedReason: on ? 'فعّل قفل دُغري' : 'أوقف قفل دُغري');
    } on LocalAuthException {
      ok = false;
    }
    if (!ok) {
      if (context.mounted) toast(context, 'لازم يكون على تلفونك قفل شاشة أو بصمة.');
      return;
    }
    store.lock = on;
    await Phone.secure(on);
    store.commit();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
    children: [
      const Heading('أكواد المحافظ'),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            for (final w in codeNames.keys)
              ListTile(
                title: Text(codeNames[w]!),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SourceBadge(store.codes[w]!.source),
                    // A direct code is too long to sit beside the name.
                    if (store.codes[w]!.code.length > 8)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Ltr(
                            store.codes[w]!.code,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                  ],
                ),
                trailing: store.codes[w]!.code.length > 8
                    ? null
                    : Ltr(
                        store.codes[w]!.code.isEmpty ? '...' : store.codes[w]!.code,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                      ),
                onTap: () => editCode(context, store, w),
              ),
          ],
        ),
      ),
      const Heading('الشريحة لكل محفظة'),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final w in walletIds)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(walletNames[w]!)),
                    // Shrinks with very large text instead of running off the panel.
                    Flexible(
                      flex: 2,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SimChoice(store: store, wallet: w),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const Heading('الحماية والمظهر'),
      Panel(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            SwitchListTile(
              title: const Text('قفل التطبيق'),
              subtitle: const Text('ببصمة التلفون أو قفل الشاشة'),
              value: store.lock,
              onChanged: (v) => _setLock(context, v),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'system', label: Text('تلقائي')),
                  ButtonSegment(value: 'light', label: Text('فاتح')),
                  ButtonSegment(value: 'dark', label: Text('غامق')),
                ],
                selected: {store.theme},
                onSelectionChanged: (s) {
                  store.theme = s.first;
                  store.commit();
                },
              ),
            ),
            const ListTile(title: Text('رمز المحفظة'), subtitle: Text('دغري ما بيطلبه وما بيحفظه.')),
            const ListTile(
              title: Text('بدون حساب وبدون إنترنت'),
              subtitle: Text('التطبيق ما إله صلاحية إنترنت، وبياناتك على تلفونك.'),
            ),
          ],
        ),
      ),
    ],
  );
}
