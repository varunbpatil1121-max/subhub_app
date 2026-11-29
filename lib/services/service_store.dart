import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/service.dart';

/// Saves sidebars between launches.
///
/// The team sidebar ([load]/[save]) is shared by everyone on this device and
/// only admins change it. Each member can also keep personal extras
/// ([loadPersonal]/[savePersonal]) that only they see.
class ServiceStore {
  static const _key = 'subhub.services';
  static String _personalKey(String email) => 'subhub.services.personal.$email';

  Future<List<Service>> load() async =>
      await _read(_key) ?? List.of(defaultServices);

  Future<void> save(List<Service> services) => _write(_key, services);

  Future<List<Service>> loadPersonal(String email) async =>
      await _read(_personalKey(email)) ?? [];

  Future<void> savePersonal(String email, List<Service> services) =>
      _write(_personalKey(email), services);

  Future<void> deletePersonal(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_personalKey(email));
  }

  /// Null when nothing is saved yet (or the saved data is unreadable).
  Future<List<Service>?> _read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return null;
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => Service.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(String key, List<Service> services) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      key,
      jsonEncode(services.map((s) => s.toJson()).toList()),
    );
  }
}
