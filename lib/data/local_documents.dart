import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class LocalDocuments {
  static const _channel = MethodChannel('lumiark/files');

  static Future<bool> save(Uint8List bytes, {required String name, required String mime}) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/export_${DateTime.now().microsecondsSinceEpoch}');
    try {
      await file.writeAsBytes(bytes, flush: true);
      return await _channel.invokeMethod<bool>('save', {'path': file.path, 'name': name, 'mime': mime}) ?? false;
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  static Future<Uint8List?> openJson() => open('application/json');

  static Future<Uint8List?> open(String mime) async {
    final path = await _channel.invokeMethod<String>('open', {'mime': mime});
    if (path == null) return null;
    final file = File(path);
    try { return await file.readAsBytes(); } finally { if (await file.exists()) await file.delete(); }
  }
}
