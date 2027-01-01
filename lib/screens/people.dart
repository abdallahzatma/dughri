import 'package:material_ui/material_ui.dart';

import '../brand.dart';
import '../core.dart';
import '../store.dart';

class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key, required this.store, required this.onPick});
  final Store store;
  final ValueChanged<Person> onPick;
  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final digits = cleanNumber(_query);
    final list = widget.store.people
        .where((p) => _query.isEmpty || p.name.contains(_query) || (digits.isNotEmpty && p.number.contains(digits)))
        .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      children: [
        TextField(
          decoration: const InputDecoration(hintText: 'دوّر بالاسم أو الرقم'),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              widget.store.people.isEmpty ? 'ضيف أول مستفيد، وبعدها بتحوّله بكبسة.' : 'ما في نتيجة.',
              textAlign: TextAlign.center,
            ),
          )
        else
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final p in list)
                  ListTile(
                    leading: Avatar(p.name),
                    title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('\u2066${spacedNumber(p.number)}\u2069، ${walletNames[p.wallet]}'),
                    trailing: IconButton(
                      tooltip: 'تعديل',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _edit(p),
                    ),
                    onTap: () => widget.onPick(p),
                  ),
              ],
            ),
          ),
        BigButton('ضيف مستفيد', quiet: true, onPressed: () => _edit(null)),
      ],
    );
  }

  Future<void> _edit(Person? person) async {
    await showPanelSheet<void>(context, (c) => _PersonForm(store: widget.store, person: person));
    if (mounted) setState(() {});
  }
}

class _PersonForm extends StatefulWidget {
  const _PersonForm({required this.store, this.person});
  final Store store;
  final Person? person;
  @override
  State<_PersonForm> createState() => _PersonFormState();
}

class _PersonFormState extends State<_PersonForm> {
  late final _name = TextEditingController(text: widget.person?.name);
  late final _number = TextEditingController(text: widget.person?.number);
  late String _wallet = widget.person?.wallet ?? widget.store.wallet;
  String? _error;
  bool _sure = false;

  @override
  void dispose() {
    _name.dispose();
    _number.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final number = cleanNumber(_number.text);
    if (name.isEmpty) return setState(() => _error = 'اكتب الاسم.');
    if (!isMobile(number)) return setState(() => _error = 'الرقم لازم يبدأ بـ 059 أو 056 ويكون ١٠ خانات.');
    final p = widget.person;
    if (p == null) {
      widget.store.people.insert(
        0,
        Person(id: DateTime.now().millisecondsSinceEpoch, name: name, number: number, wallet: _wallet),
      );
    } else {
      p
        ..name = name
        ..number = number
        ..wallet = _wallet;
    }
    widget.store.commit();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        widget.person == null ? 'مستفيد جديد' : 'تعديل مستفيد',
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _name,
        decoration: const InputDecoration(labelText: 'الاسم'),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _number,
        keyboardType: TextInputType.phone,
        textDirection: TextDirection.ltr,
        decoration: const InputDecoration(labelText: 'الرقم'),
      ),
      const SizedBox(height: 10),
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [for (final w in walletIds) ButtonSegment(value: w, label: WalletLabel(w))],
        selected: {_wallet},
        onSelectionChanged: (s) => setState(() => _wallet = s.first),
        style: SegmentedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
      ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_error!, style: TextStyle(color: context.tones.bad)),
        ),
      BigButton('احفظ', onPressed: _save),
      if (widget.person != null)
        BigButton(
          _sure ? 'اكبس كمان مرة للحذف' : 'احذفه',
          quiet: true,
          onPressed: () {
            if (!_sure) return setState(() => _sure = true);
            widget.store.people.remove(widget.person);
            widget.store.commit();
            Navigator.pop(context);
          },
        ),
    ],
  );
}
