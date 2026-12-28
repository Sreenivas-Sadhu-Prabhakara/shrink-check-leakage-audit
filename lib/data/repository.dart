import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/book.dart';

/// What was found in storage when the app opened.
sealed class Loaded {
  const Loaded();
}

class LoadedOk extends Loaded {
  const LoadedOk(this.data);
  final AppData data;
}

/// Something was stored, but it cannot be read. The app stops and says so;
/// it never opens a damaged file as an empty one.
class LoadedDamaged extends Loaded {
  const LoadedDamaged(this.raw, this.why);
  final String raw;
  final String why;
}

/// Reads and writes everything as one JSON document in the phone's own app
/// storage. There is no server and no sync; nothing here opens a socket.
class Repository {
  Repository(SharedPreferences prefs) : _prefs = prefs;

  /// For a phone that will not give the app storage: it still works, keeps
  /// nothing, and says so.
  Repository.unavailable() : _prefs = null;

  static const String key = 'shrinkcheck.data.v1';
  static const String setAsideKey = 'shrinkcheck.damaged';

  final SharedPreferences? _prefs;
  bool get isPersistent => _prefs != null;

  Loaded load() {
    final raw = _prefs?.getString(key);
    if (raw == null) return const LoadedOk(AppData.empty); // first launch
    if (raw.trim().isEmpty) return const LoadedDamaged('', 'The saved data is empty.');
    try {
      return LoadedOk(AppData.fromJson(jsonDecode(raw)));
    } on FormatException catch (e) {
      return LoadedDamaged(raw, e.message);
    } on TypeError catch (e) {
      return LoadedDamaged(raw, e.toString());
    }
  }

  Future<bool> save(AppData d) async {
    final p = _prefs;
    if (p == null) return false;
    try {
      return await p.setString(key, jsonEncode(d.toJson()));
    } on Exception {
      return false;
    }
  }

  /// Moves a damaged document to a side key (kept, not deleted) so the app
  /// can start empty. Returns false if that could not be stored.
  Future<bool> setAside(String raw) async {
    final p = _prefs;
    if (p == null) return false;
    final stamp = DateTime.now().toIso8601String();
    if (!await p.setString('$setAsideKey.$stamp', raw)) return false;
    return p.remove(key);
  }
}
