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
        'إذا في صيغة مباشرة بتعرفها، حط {number} مكان الرقم و {amount} مكان المبلغ. لا تحط رمزك السري أبدًا.',
        style: TextStyle(fontSize: 13),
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
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(walletNames[w]!),
                    SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 0, label: Text('تلقائي')),
                        ButtonSegment(value: 1, label: Text('١')),
                        ButtonSegment(value: 2, label: Text('٢')),
                      ],
                      selected: {store.sims[w]!},
                      onSelectionChanged: (s) {
                        store.sims[w] = s.first;
                        store.commit();
                      },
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
