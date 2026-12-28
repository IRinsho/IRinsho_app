import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NavigationLayout extends ChangeNotifier {
  NavigationLayout._();
  static final instance = NavigationLayout._();
  static const defaults = [0, 1, 2, 3, 5];
  static const destinations = <int, (IconData, String)>{
    0: (Icons.home_rounded, '首页'), 1: (Icons.article_rounded, '笔记'),
    2: (Icons.live_tv_rounded, '番剧'), 3: (Icons.photo_library_rounded, '相册'),
    5: (Icons.person_rounded, '我的'),
  };
  List<int> visible = List.of(defaults);
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('navigation_layout') ?? const [];
    final parsed = saved.map(int.tryParse).whereType<int>().where(destinations.containsKey).toSet().toList();
    if (parsed.contains(0) && parsed.contains(5)) visible = parsed;
    notifyListeners();
  }
  Future<void> save(List<int> items) async {
    if (!items.contains(0) || !items.contains(5)) return;
    visible = List.of(items);
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('navigation_layout', visible.map((e) => e.toString()).toList());
  }
}
