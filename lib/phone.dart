import 'package:flutter/services.dart';

import 'core.dart';

/// The few things that need Android itself. See MainActivity.kt.
class Phone {
  static const _channel = MethodChannel('ps.dughri/phone');

  /// Returns true if the call started, false if only the dialer was opened.
  /// Throws with code `no_sim` or `sim_permission` instead of calling from another SIM.
  /// [number] and [amount] are what the user still has to type in the network's menu:
  /// the number is copied, and the reminder gets a copy button for each.
  static Future<bool> dial(
    String code, {
    required int sim,
    required String title,
    required String text,
    String? number,
    String? amount,
  }) async =>
      await _channel.invokeMethod<String>('dial', {
        'code': code,
        'sim': sim,
        'title': title,
        'text': text,
        'number': number,
        'amount': amount,
      }) ==
      'called';

  /// The mobile numbers saved on the phone, or null if reading them is not allowed.
  /// Shows Android's permission question only when [ask] is true.
  static Future<List<Contact>?> contacts({bool ask = false}) async {
    final rows = await _channel.invokeListMethod<Map>('contacts', {'ask': ask});
    return rows == null
        ? null
        : mobileContacts([for (final r in rows) (name: r['name'] as String, number: r['number'] as String)]);
  }

  static Future<void> openAppSettings() => _channel.invokeMethod('appSettings');

  static Future<void> clearReminder() => _channel.invokeMethod('clear');

  /// Hides the app's content in the recent-apps list and blocks screenshots.
  static Future<void> secure(bool on) => _channel.invokeMethod('secure', {'on': on});
}
