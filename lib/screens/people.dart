import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../brand.dart';
import '../core.dart';
import '../phone.dart';
import '../store.dart';

class PeopleScreen extends StatefulWidget {
  const PeopleScreen({super.key, required this.store, required this.onPick, required this.onPickContact});
  final Store store;
  final ValueChanged<Person> onPick;
  final ValueChanged<Contact> onPickContact;
  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  String _query = '';
  bool _reading = false;
  String? _contactsError;

  Store get store => widget.store;

  bool _matches(String name, String number) {
    final digits = cleanNumber(_query);
    return _query.isEmpty ||
        foldName(name).contains(foldName(_query)) ||
        (digits.isNotEmpty && number.contains(digits));
  }

  Future<void> _readContacts() async {
    setState(() {
      _reading = true;
      _contactsError = null;
    });
    String? error;
    try {
      if (!await store.loadContacts(ask: true)) {
        error = 'دغري مش مسموح إله يقرأ الأسماء. اسمح بـ«جهات الاتصال» من إعدادات التلفون.';
      }
    } on PlatformException {
      error = 'ما قدرت أقرأ الأسماء من التلفون. جرّب كمان مرة.';
    }
    if (mounted) {
      setState(() {
        _reading = false;
        _contactsError = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final saved = store.people.where((p) => _matches(p.name, p.number)).toList();
    final savedNumbers = {for (final p in store.people) p.number};
    final all = store.contacts;
    final contacts = [
      for (final c in all ?? const <Contact>[])
        if (!savedNumbers.contains(c.number) && _matches(c.name, c.number)) c,
    ];
    final String? empty = saved.isNotEmpty || contacts.isNotEmpty
        ? null
        : _query.isNotEmpty && (store.people.isNotEmpty || all != null)
        ? 'ما في نتيجة.'
        : all != null
        ? 'ما لقيت على التلفون أرقام بتبدأ بـ 059 أو 056.'
        : 'اقرأ الأسماء من تلفونك، أو ضيف مستفيد بإيدك.';
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
          sliver: SliverList.list(
            children: [
              TextField(
                decoration: const InputDecoration(hintText: 'دوّر بالاسم أو الرقم'),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
              const SizedBox(height: 12),
              if (empty != null)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(empty, textAlign: TextAlign.center),
                ),
              if (saved.isNotEmpty)
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: [
                      for (final p in saved)
                        ListTile(
                          leading: Avatar(p.name),
                          title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text('\u2066${spacedNumber(p.number)}\u2069، ${walletNames[p.wallet]}'),
                          trailing: IconButton(
                            tooltip: 'تعديل',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _edit(person: p),
                          ),
                          onTap: () => widget.onPick(p),
                        ),
                    ],
                  ),
                ),
              if (all == null) ...[
                BigButton('اقرأ الأسماء من التلفون', onPressed: _reading ? null : _readContacts),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'الأسماء بتضل على تلفونك، ودغري ما إله صلاحية إنترنت.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                if (_contactsError != null) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _contactsError!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.tones.bad),
                    ),
                  ),
                  const TextButton(onPressed: Phone.openAppSettings, child: Text('افتح إعدادات التلفون')),
                ],
              ],
              BigButton('ضيف مستفيد', quiet: true, onPressed: () => _edit()),
              if (contacts.isNotEmpty) const Heading('من أسماء التلفون'),
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          sliver: DecoratedSliver(
            decoration: BoxDecoration(color: context.tones.surface, borderRadius: BorderRadius.circular(26)),
            // Built row by row, since a phone can hold thousands of names.
            sliver: SliverList.builder(
              itemCount: contacts.length,
              itemBuilder: (context, i) {
                final c = contacts[i];
                return Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    leading: Avatar(c.name),
                    title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('\u2066${spacedNumber(c.number)}\u2069'),
                    trailing: IconButton(
                      tooltip: 'احفظه بالمستفيدين',
                      icon: const Icon(Icons.person_add_alt_outlined),
                      onPressed: () => _edit(contact: c),
                    ),
                    onTap: () => widget.onPickContact(c),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _edit({Person? person, Contact? contact}) async {
    await showPanelSheet<void>(context, (c) => _PersonForm(store: store, person: person, contact: contact));
    if (mounted) setState(() {});
  }
}

class _PersonForm extends StatefulWidget {
  const _PersonForm({required this.store, this.person, this.contact});
  final Store store;

  /// Fills a new person's form from the phone.
  final Contact? contact;
  final Person? person;
  @override
  State<_PersonForm> createState() => _PersonFormState();
}

class _PersonFormState extends State<_PersonForm> {
  late final _name = TextEditingController(text: widget.person?.name ?? widget.contact?.name);
  late final _number = TextEditingController(text: widget.person?.number ?? widget.contact?.number);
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
    if (!isMobile(number)) return setState(() => _error = 'الرقم لازم يبدأ بـ 059 أو 056 ويكون 10 خانات.');
    final p = widget.person;
    final same = widget.store.personByNumber(number);
    if (same != null && same != p) return setState(() => _error = 'هالرقم محفوظ عندك باسم «${same.name}».');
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
