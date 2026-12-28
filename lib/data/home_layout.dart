import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeLayout extends ChangeNotifier {
  HomeLayout._();
  static final instance = HomeLayout._();
  static const defaults = ['resume', 'daily', 'calendar', 'shelves'];
  List<String> order = List.of(defaults);
  int density = 1;
  bool adaptive = true;
  bool parallax = true;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('home_sections') ?? const [];
    order = [...saved.where(defaults.contains).toSet(), ...defaults.where((e) => !saved.contains(e))];
    density = (prefs.getInt('home_density') ?? 1).clamp(0, 2);
    adaptive = prefs.getBool('home_adaptive') ?? true;
    parallax = prefs.getBool('home_parallax') ?? true;
    notifyListeners();
  }

  Future<void> setVisuals({required bool adaptive, required bool parallax}) async {
    this.adaptive = adaptive;
    this.parallax = parallax;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('home_adaptive', adaptive);
    await prefs.setBool('home_parallax', parallax);
  }

  List<String> effectiveOrder(DateTime now, {required bool hasResume}) {
    if (!adaptive) return order;
    final first = hasResume && (now.hour >= 18 || now.hour < 6) ? 'resume'
      : now.weekday >= DateTime.saturday ? 'daily' : 'calendar';
    return [first, ...order.where((e) => e != first)];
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
