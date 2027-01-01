import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core.dart';

/// Everything the app remembers. It stays on the phone, and holds no PIN.
class Store extends ChangeNotifier {
  Store(this._prefs) {
    _load();
  }
  static const _key = 'dughri.v1';

  /// Raise this whenever [defaultCodes] changes, so old installs pick the change up.
  static const _codesRev = 3;
  final SharedPreferences _prefs;

  String wallet = 'bop';
  String theme = 'system';
  bool lock = false;
  String myNumber = '';
  final sims = <String, int>{for (final w in walletIds) w: 0}; // 0 = let Android decide
  final codes = <String, CodeConfig>{...defaultCodes};
  final people = <Person>[];
  final txs = <Tx>[]; // newest first

  void _load() {
    final raw = _prefs.getString(_key);
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      wallet = walletIds.contains(j['wallet']) ? j['wallet'] : 'bop';
      theme = j['theme'] ?? 'system';
      lock = j['lock'] ?? false;
      myNumber = j['myNumber'] ?? '';
      for (final w in walletIds) {
        sims[w] = j['sims']?[w] ?? 0;
      }
      for (final w in codeNames.keys) {
        if (j['codes']?[w] != null) {
          final saved = CodeConfig.fromJson(j['codes'][w]);
          // Codes the app itself supplied follow its newer defaults; codes the user typed stay.
          final supplied = saved.source != CodeSource.user;
          if (j['codesRev'] == _codesRev || !supplied) codes[w] = saved;
        }
      }
      people.addAll((j['people'] as List? ?? []).map((e) => Person.fromJson(e)));
      txs.addAll((j['txs'] as List? ?? []).map((e) => Tx.fromJson(e)));
    } catch (e) {
      // Keep the unreadable copy instead of overwriting it on the next save.
      _prefs.setString('$_key.unreadable', raw);
      debugPrint('Could not read saved data: $e');
    }
  }

  /// Saves and redraws. Call after any change to the fields above.
  void commit() {
    _prefs.setString(
      _key,
      jsonEncode({
        'wallet': wallet,
        'theme': theme,
        'lock': lock,
        'myNumber': myNumber,
        'sims': sims,
        'codesRev': _codesRev,
        'codes': {for (final e in codes.entries) e.key: e.value.toJson()},
        'people': [for (final p in people) p.toJson()],
        'txs': [for (final t in txs) t.toJson()],
      }),
    );
    notifyListeners();
  }

  Person? personByNumber(String number) => people.where((p) => p.number == number).firstOrNull;
}
