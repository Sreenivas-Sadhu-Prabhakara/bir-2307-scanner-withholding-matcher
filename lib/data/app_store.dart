import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/books.dart';
import '../domain/certificate.dart';
import '../domain/matcher.dart';
import '../domain/sawt.dart';

/// Everything the app knows, kept in the device's own app storage as one JSON
/// document. Nothing leaves the device unless the user shares a file.
class AppStore extends ChangeNotifier {
  AppStore(this._prefs) {
    _load();
  }

  static const String _key = 'sawt2307.v1';

  /// Null when the device would not give the app storage: the app still
  /// works for the session and says it cannot keep anything.
  final SharedPreferences? _prefs;

  Settings settings = Settings(year: DateTime.now().year);
  List<Certificate> certificates = [];
  List<BookedIncome> books = [];
  int _nextId = 1;

  bool get canPersist => _prefs != null;

  void _load() {
    final raw = _prefs?.getString(_key);
    if (raw == null) return;
    try {
      final j = (jsonDecode(raw) as Map).cast<String, Object?>();
      settings = Settings.fromJson(
        (j['settings'] as Map).cast<String, Object?>(),
      );
      certificates = [
        for (final c in j['certificates'] as List)
          Certificate.fromJson((c as Map).cast<String, Object?>()),
      ];
      books = [
        for (final b in j['books'] as List)
          ?BookedIncome.fromJson((b as Map).cast<String, Object?>()),
      ];
      _nextId = (j['nextId'] as num?)?.toInt() ?? certificates.length + 1;
    } on Object {
      // Unreadable data is set aside, not overwritten by the next save.
      _prefs?.setString('$_key.unreadable', raw);
    }
  }

  void _changed() {
    _prefs?.setString(
      _key,
      jsonEncode({
        'settings': settings.toJson(),
        'certificates': [for (final c in certificates) c.toJson()],
        'books': [for (final b in books) b.toJson()],
        'nextId': _nextId,
      }),
    );
    notifyListeners();
  }

  String newId() => 'c${_nextId++}';

  void saveCertificate(Certificate c) {
    final i = certificates.indexWhere((x) => x.id == c.id);
    if (i < 0) {
      certificates.add(c);
    } else {
      certificates[i] = c;
    }
    _changed();
  }

  void deleteCertificate(String id) {
    certificates.removeWhere((c) => c.id == id);
    _changed();
  }

  void saveSettings(Settings s) {
    settings = s;
    _changed();
  }

  void addBooks(List<BookedIncome> rows) {
    books.addAll(rows);
    _changed();
  }

  void removeBook(BookedIncome row) {
    books.remove(row);
    _changed();
  }

  void clearBooks() {
    books.clear();
    _changed();
  }

  Reconciliation get reconciliation => reconcile(
    countable(certificates, settings),
    books,
    settings.period,
    tolerance: settings.tolerance,
  );

  Sawt get sawt => buildSawt(certificates, settings);
}
