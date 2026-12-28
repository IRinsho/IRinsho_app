import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Copies legacy secrets only after secure storage confirms the write.
class SecretStore {
  static const _secure = FlutterSecureStorage();

  static Future<String> read(String key, SharedPreferences prefs) async {
    final legacy = prefs.getString(key) ?? '';
    try {
      final value = await _secure.read(key: key);
      if (value != null) {
        if (legacy.isNotEmpty) await prefs.remove(key);
        return value;
      }
      if (legacy.isNotEmpty) {
        await _secure.write(key: key, value: legacy);
        if (await _secure.read(key: key) == legacy) await prefs.remove(key);
      }
    } catch (_) {
      // Retain the original value if the platform store is unavailable.
    }
    return legacy;
  }

  static Future<void> write(String key, String value) async {
    if (value.isEmpty) {
      await _secure.delete(key: key);
    } else {
      await _secure.write(key: key, value: value);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}
