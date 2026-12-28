import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeLayout extends ChangeNotifier {
  HomeLayout._();
  static final instance = HomeLayout._();
  static const defaults = ['resume', 'daily', 'calendar', 'shelves'];
  List<String> order = List.of(defaults);
  int density = 1;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('home_sections') ?? const [];
    order = [...saved.where(defaults.contains).toSet(), ...defaults.where((e) => !saved.contains(e))];
    density = (prefs.getInt('home_density') ?? 1).clamp(0, 2);
    notifyListeners();
  }

  Future<void> update(List<String> next, int level) async {
    order = [...next];
    density = level;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('home_sections', order);
    await prefs.setInt('home_density', density);
  }
}
