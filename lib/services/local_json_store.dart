import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

typedef JsonMap = Map<String, dynamic>;

class LocalJsonStore {
  LocalJsonStore._(this.namespace);

  final String namespace;

  static final Map<String, LocalJsonStore> _instances = {};
  static final Map<String, JsonMap> _cache = {};

  static LocalJsonStore forNamespace(String namespace) {
    return _instances.putIfAbsent(
      namespace,
      () => LocalJsonStore._(namespace),
    );
  }

  Future<JsonMap> readMap() async {
    final JsonMap fallback = JsonMap.from(_cache[namespace] ?? {});
    if (kIsWeb) return fallback;

    try {
      final String path = Directory.systemTemp.path;
      final String sep = Platform.pathSeparator;
      final File file = File('$path${sep}bhookh_radar_$namespace.json');
      if (!await file.exists()) return fallback;

      final String raw = await file.readAsString();
      if (raw.trim().isEmpty) return fallback;

      final Object? decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _cache[namespace] = JsonMap.from(decoded);
        return decoded;
      }
    } catch (_) {}

    return fallback;
  }

  Future<void> writeMap(JsonMap data) async {
    _cache[namespace] = JsonMap.from(data);
    if (kIsWeb) return;

    try {
      final String path = Directory.systemTemp.path;
      final String sep = Platform.pathSeparator;
      final File file = File('$path${sep}bhookh_radar_$namespace.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(data), flush: true);
    } catch (_) {}
  }
}
