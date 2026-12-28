import 'dart:io';

import 'package:flutter/services.dart';

class SystemPlayback {
  static const _channel = MethodChannel('lumiark/playback');
  static void listen(Future<void> Function(String action, int position) onAction) {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'action') {
        final data = (call.arguments as Map).cast<String, dynamic>();
        await onAction(data['action'] as String? ?? '', (data['position'] as num?)?.toInt() ?? 0);
      }
    });
  }
  static Future<void> update(Map<String, dynamic> state) async {
    if (!Platform.isAndroid) return;
    try { await _channel.invokeMethod<void>('update', state); } catch (_) {}
  }
  static Future<void> stop() async {
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler(null);
    try { await _channel.invokeMethod<void>('stop'); } catch (_) {}
  }
  static Future<void> userPaused() async {
    if (!Platform.isAndroid) return;
    try { await _channel.invokeMethod<void>('userPaused'); } catch (_) {}
  }
  static Future<Map<String, dynamic>> display() async {
    if (!Platform.isAndroid) return {};
    try { return (await _channel.invokeMapMethod<String, dynamic>('display')) ?? {}; } catch (_) { return {}; }
  }
}
