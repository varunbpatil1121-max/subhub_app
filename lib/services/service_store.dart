import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/service.dart';

/// Saves the user's sidebar (which services, in what order) between launches.
class ServiceStore {
  static const _key = 'subhub.services';

  Future<List<Service>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return List.of(defaultServices);
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => Service.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return List.of(defaultServices);
    }
  }

  Future<void> save(List<Service> services) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(services.map((s) => s.toJson()).toList()),
    );
  }
}
