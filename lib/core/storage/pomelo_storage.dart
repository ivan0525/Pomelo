import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/profile_models.dart';
import '../models/settings_models.dart';

class PomeloStorage {
  PomeloStorage(this._prefs);

  static const _settingsKey = 'pomelo.settings.v1';
  static const _profilesKey = 'pomelo.profiles.v1';
  static const _activeProfileKey = 'pomelo.active_profile_id.v1';
  static const _notifPromptedKey = 'pomelo.notif_prompted.v1';

  final SharedPreferences _prefs;

  AppSettings loadSettings({bool? desktopDefaults}) {
    final useDesktopDefaults = desktopDefaults ?? Platform.isWindows;
    final defaultSettings = useDesktopDefaults
        ? const AppSettings(tunEnabled: false, systemProxyEnabled: true)
        : const AppSettings();
    final raw = _prefs.getString(_settingsKey);
    if (raw == null || raw.isEmpty) return defaultSettings;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AppSettings.fromJson(decoded);
      }
    } catch (_) {
      // Fallback to defaults on corrupted storage
    }
    return defaultSettings;
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  List<Profile> loadProfiles() {
    final raw = _prefs.getString(_profilesKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(Profile.fromJson)
            .toList();
      }
    } catch (_) {
      // Fallback
    }
    return const [];
  }

  Future<void> saveProfiles(List<Profile> profiles) async {
    await _prefs.setString(
      _profilesKey,
      jsonEncode(profiles.map((e) => e.toJson()).toList()),
    );
  }

  String? loadActiveProfileId() => _prefs.getString(_activeProfileKey);

  Future<void> saveActiveProfileId(String? id) async {
    if (id == null) {
      await _prefs.remove(_activeProfileKey);
    } else {
      await _prefs.setString(_activeProfileKey, id);
    }
  }

  bool loadNotificationPrompted() => _prefs.getBool(_notifPromptedKey) ?? false;

  Future<void> saveNotificationPrompted(bool value) async {
    await _prefs.setBool(_notifPromptedKey, value);
  }

  Future<Directory> resolveHomeDir({String? sharedContainerDir}) async {
    final basePath = (sharedContainerDir != null && sharedContainerDir.isNotEmpty)
        ? sharedContainerDir
        : (await getApplicationSupportDirectory()).path;
    final home = Directory(p.join(basePath, 'mihomo'));
    if (!await home.exists()) {
      await home.create(recursive: true);
    }
    return home;
  }

  Future<File> writeProfileFile(String profileId, String rawYaml) async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory(p.join(base.path, 'profiles'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final file = File(p.join(dir.path, '$profileId.yaml'));
    return file.writeAsString(rawYaml);
  }

  Future<void> deleteProfileFile(String filePath) async {
    final file = File(filePath);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
