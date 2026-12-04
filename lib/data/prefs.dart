import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

/// Tiny on-device key/value store for local-only settings.
class Prefs {
  static Map<String, dynamic>? _cache;

  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}prefs.json');
  }

  static Future<Map<String, dynamic>> _load() async {
    if (_cache != null) return _cache!;
    if (kIsWeb) return _cache = {}; // only used for native-only settings
    try {
      final f = await _file();
      _cache = f.existsSync() ? jsonDecode(await f.readAsString()) as Map<String, dynamic> : {};
    } catch (_) {
      _cache = {};
    }
    return _cache!;
  }

  static Future<bool> getBool(String key) async => (await _load())[key] == true;

  static Future<void> setBool(String key, bool value) async {
    final m = await _load();
    m[key] = value;
    if (kIsWeb) return;
    final f = await _file();
    f.parent.createSync(recursive: true);
    await f.writeAsString(jsonEncode(m));
  }
}
