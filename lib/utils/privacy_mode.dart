import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/supabase_config.dart';

class PrivacyMode extends InheritedNotifier<ValueNotifier<bool>> {
  static final _state = ValueNotifier(false);
  static const _key = 'privacy_mode';
  PrivacyMode({super.key, required super.child}) : super(notifier: _state);

  static bool get enabled => _state.value;
  static bool watch(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<PrivacyMode>()
          ?.notifier
          ?.value ??
      enabled;

  static Future<void> load() async {
    _state.value =
        (await SharedPreferences.getInstance()).getBool(_key) ?? false;
  }

  static Future<void> change(bool value) async {
    _state.value = value;
    await (await SharedPreferences.getInstance()).setBool(_key, value);
    try {
      await SupabaseConfig.client.rpc(
        'record_privacy_mode',
        params: {'enabled': value},
      );
    } catch (_) {
      // Local masking must still work offline.
    }
  }
}
