import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class SettingsService {
  static final SettingsService _instance = SettingsService._internal();
  factory SettingsService() => _instance;
  SettingsService._internal();

  Map<String, dynamic> _settings = {};
  late String _fileName;

  // Default settings
  static const Map<String, dynamic> _defaultSettings = {
    'notifications_enabled': true,
    'location_services_enabled': true,
    'auto_share_location': false,
    'sound_alerts': true,
    'vibration_alerts': true,
    'alert_radius': 1.0,
  };

  Future<void> initialize() async {
    try {
      print('🔧 Initializing settings service...');
      
      // Get the app's documents directory
      final directory = await getApplicationDocumentsDirectory();
      if (directory != null) {
        _fileName = '${directory.path}/app_settings.json';
        print('📁 Settings file path: $_fileName');
        
        // Try to load from file first
        final file = File(_fileName);
        if (await file.exists()) {
          print('📁 Loading settings from file...');
          final content = await file.readAsString();
          _settings = Map<String, dynamic>.from(json.decode(content));
          print('✅ Settings loaded from file: $_settings');
        } else {
          print('📁 No settings file found, using defaults...');
          _settings = Map.from(_defaultSettings);
          await _saveToFile();
          print('✅ Default settings saved to file');
        }
      } else {
        print('❌ Could not get documents directory');
        print('🔄 Using in-memory defaults...');
        _settings = Map.from(_defaultSettings);
      }
    } catch (e) {
      print('❌ Error initializing settings: $e');
      print('🔄 Using in-memory defaults...');
      _settings = Map.from(_defaultSettings);
    }
  }

  Future<void> _saveToFile() async {
    try {
      if (_fileName.isEmpty) {
        print('❌ No file path available, skipping save');
        return;
      }
      
      final file = File(_fileName);
      final content = json.encode(_settings);
      await file.writeAsString(content);
      print('💾 Settings saved to file');
    } catch (e) {
      print('❌ Error saving settings to file: $e');
    }
  }

  Future<void> setBool(String key, bool value) async {
    _settings[key] = value;
    print('💾 Setting $key to $value');
    await _saveToFile();
  }

  Future<void> setDouble(String key, double value) async {
    _settings[key] = value;
    print('💾 Setting $key to $value');
    await _saveToFile();
  }

  bool getBool(String key, {bool defaultValue = false}) {
    final value = _settings[key];
    if (value is bool) return value;
    if (value is int) return value == 1;
    if (value is String) return value.toLowerCase() == 'true';
    return defaultValue;
  }

  double getDouble(String key, {double defaultValue = 0.0}) {
    final value = _settings[key];
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? defaultValue;
    return defaultValue;
  }

  Map<String, dynamic> getAll() {
    return Map.from(_settings);
  }

  Future<void> clear() async {
    _settings = Map.from(_defaultSettings);
    await _saveToFile();
    print('🗑️ Settings cleared and reset to defaults');
  }
}
