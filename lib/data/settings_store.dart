import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/health_models.dart';

class AppSettings {
  const AppSettings({
    this.profile,
    this.apiKey,
    this.useMock = true,
    this.lastDeviceMac,
    this.lastDeviceName,
    this.lastSync,
  });

  /// null = ยังไม่ผ่าน onboarding
  final UserProfile? profile;
  final String? apiKey;
  final bool useMock;
  final String? lastDeviceMac;
  final String? lastDeviceName;
  final DateTime? lastSync;

  bool get hasApiKey => apiKey != null && apiKey!.trim().isNotEmpty;

  AppSettings copyWith({
    UserProfile? profile,
    String? apiKey,
    bool? useMock,
    String? lastDeviceMac,
    String? lastDeviceName,
    DateTime? lastSync,
  }) => AppSettings(
    profile: profile ?? this.profile,
    apiKey: apiKey ?? this.apiKey,
    useMock: useMock ?? this.useMock,
    lastDeviceMac: lastDeviceMac ?? this.lastDeviceMac,
    lastDeviceName: lastDeviceName ?? this.lastDeviceName,
    lastSync: lastSync ?? this.lastSync,
  );
}

/// เก็บ API key ใน secure storage (Keystore) ส่วนค่าอื่นเก็บใน SharedPreferences
class SettingsStore {
  static const _secure = FlutterSecureStorage();
  static const _kApiKey = 'claude_api_key';
  static const _kProfile = 'profile';
  static const _kMock = 'use_mock';
  static const _kMac = 'last_mac';
  static const _kName = 'last_name';
  static const _kSync = 'last_sync';

  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    String? key;
    try {
      key = await _secure.read(key: _kApiKey);
    } catch (_) {
      key = null;
    }
    final profileJson = prefs.getString(_kProfile);
    final sync = prefs.getInt(_kSync);
    return AppSettings(
      profile: profileJson == null ? null : UserProfile.fromJson(jsonDecode(profileJson) as Map<String, Object?>),
      apiKey: key,
      useMock: prefs.getBool(_kMock) ?? true,
      lastDeviceMac: prefs.getString(_kMac),
      lastDeviceName: prefs.getString(_kName),
      lastSync: sync == null ? null : DateTime.fromMillisecondsSinceEpoch(sync),
    );
  }

  Future<void> saveProfile(UserProfile p) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kProfile, jsonEncode(p.toJson()));
  }

  Future<void> saveApiKey(String key) =>
      key.trim().isEmpty ? _secure.delete(key: _kApiKey) : _secure.write(key: _kApiKey, value: key.trim());

  Future<void> saveUseMock(bool v) async => (await SharedPreferences.getInstance()).setBool(_kMock, v);

  Future<void> saveLastDevice(String mac, String name) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kMac, mac);
    await prefs.setString(_kName, name);
  }

  Future<void> saveLastSync(DateTime t) async =>
      (await SharedPreferences.getInstance()).setInt(_kSync, t.millisecondsSinceEpoch);
}
