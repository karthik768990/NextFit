import 'dart:convert';

import 'package:flutter/services.dart';

/// Talks to the Android side, which keeps the days and changes icon and widget by itself at midnight and at 7 PM.
/// A plugin and not part of MainActivity, because it is also needed when Android runs the app without a screen.
abstract final class NextfitBrand {
  static const _channel = MethodChannel('nextfit/icon');

  /// [days] holds, per date (2026-12-21): the variant, the widget's text until 7 PM, and its text after that.
  /// Without [icon] the launcher icon stays classic.
  static Future<void> show({required bool icon, required Map<String, (String, String, String)> days}) =>
      _channel.invokeMethod('show', jsonEncode({'icon': icon, 'days': {for (final e in days.entries) e.key: [e.value.$1, e.value.$2, e.value.$3]}}));

  /// Called when the widget was pressed while the app was already open.
  static void onHome(void Function() go) => _channel.setMethodCallHandler((call) async {
        if (call.method == 'home') go();
      });
}
