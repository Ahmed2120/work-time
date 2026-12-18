import 'package:shared_preferences/shared_preferences.dart';

class CacheHelper {
  static SharedPreferences? _sharedPreferences;
  static SharedPreferences get sharedPreferences => _sharedPreferences!;
  static bool get isInitialized => _sharedPreferences != null;

  static Future<void> init() async {
    _sharedPreferences = await SharedPreferences.getInstance();
  }

  static Future<bool> saveData(
      {required String key, required dynamic value}) async {
    final prefs = _sharedPreferences;
    if (prefs == null) return false;
    if (value is String) return await prefs.setString(key, value);
    if (value is int) return await prefs.setInt(key, value);
    if (value is bool) return await prefs.setBool(key, value);
    if (value is double) return await prefs.setDouble(key, value);
    return await prefs.setString(key, value.toString());
  }

  static dynamic getData({required String key}) {
    return _sharedPreferences?.get(key);
  }

  static Future<bool> removeData({required String key}) async {
    final prefs = _sharedPreferences;
    if (prefs == null) return false;
    return await prefs.remove(key);
  }

  static Future<bool> clear() async {
    final prefs = _sharedPreferences;
    if (prefs == null) return false;
    return await prefs.clear();
  }
}
bool trial = true;
bool iSEXIST = false;





