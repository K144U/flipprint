import 'package:shared_preferences/shared_preferences.dart';

import '../models/printer_profile.dart';

/// Persists custom calibrated printer profiles and the active selected profile
/// locally on-device (100% offline, zero telemetry).
class ProfileRepository {
  static const _customProfilesKey = 'flipprint_custom_profiles_v1';
  static const _activeProfileIdKey = 'flipprint_active_profile_id_v1';
  static const _bindingEdgeKey = 'flipprint_default_binding_v1';

  Future<List<PrinterProfile>> loadAllProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_customProfilesKey);
    final custom = <PrinterProfile>[];
    if (raw != null && raw.isNotEmpty) {
      try {
        custom.addAll(PrinterProfile.decodeList(raw));
      } catch (_) {
        // Ignore corrupt local state gracefully.
      }
    }
    return [...custom, ...PrinterProfile.defaultPresets];
  }

  Future<String> loadActiveProfileId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_activeProfileIdKey) ??
        PrinterProfile.defaultPresets.first.id;
  }

  Future<void> saveActiveProfileId(String id) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_activeProfileIdKey, id);
  }

  Future<BindingEdge> loadDefaultBinding() async {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_bindingEdgeKey);
    return name == BindingEdge.shortEdge.name
        ? BindingEdge.shortEdge
        : BindingEdge.longEdge;
  }

  Future<void> saveDefaultBinding(BindingEdge edge) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_bindingEdgeKey, edge.name);
  }

  Future<void> saveCustomProfile(PrinterProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_customProfilesKey);
    final custom = (raw != null && raw.isNotEmpty)
        ? PrinterProfile.decodeList(raw)
        : <PrinterProfile>[];

    final existingIdx = custom.indexWhere((p) => p.id == profile.id);
    if (existingIdx >= 0) {
      custom[existingIdx] = profile;
    } else {
      custom.insert(0, profile);
    }

    await prefs.setString(_customProfilesKey, PrinterProfile.encodeList(custom));
    await prefs.setString(_activeProfileIdKey, profile.id);
  }

  Future<void> deleteCustomProfile(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_customProfilesKey);
    if (raw == null || raw.isEmpty) return;

    final custom = PrinterProfile.decodeList(raw)
      ..removeWhere((p) => p.id == id);
    await prefs.setString(_customProfilesKey, PrinterProfile.encodeList(custom));

    final activeId = prefs.getString(_activeProfileIdKey);
    if (activeId == id) {
      await prefs.setString(
        _activeProfileIdKey,
        PrinterProfile.defaultPresets.first.id,
      );
    }
  }
}
