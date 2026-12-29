import 'package:flutter/services.dart';

/// The few things that need Android itself. See MainActivity.kt.
class Phone {
  static const _channel = MethodChannel('ps.dughri/phone');

  /// Returns true if the call started, false if only the dialer was opened.
  static Future<bool> dial(String code, {required int sim, required String title, required String text}) async =>
      await _channel.invokeMethod<String>('dial', {'code': code, 'sim': sim, 'title': title, 'text': text}) == 'called';

  static Future<void> clearReminder() => _channel.invokeMethod('clear');

  /// Hides the app's content in the recent-apps list and blocks screenshots.
  static Future<void> secure(bool on) => _channel.invokeMethod('secure', {'on': on});
}
