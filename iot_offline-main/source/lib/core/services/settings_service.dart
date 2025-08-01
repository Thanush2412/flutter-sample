import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class SettingsService {
  static const String _fileName = 'settings.json';

  static Future<File> _getSettingsFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  static Future<Map<String, dynamic>> _readSettings() async {
    try {
      final file = await _getSettingsFile();
      if (await file.exists()) {
        final contents = await file.readAsString();
        return jsonDecode(contents) as Map<String, dynamic>;
      }
    } catch (_) {}
    return {};
  }

  static Future<void> _writeSettings(Map<String, dynamic> settings) async {
    final file = await _getSettingsFile();
    await file.writeAsString(jsonEncode(settings));
  }

  static Future<int> getInterval() async {
    final settings = await _readSettings();
    return settings['auto_reload_interval_seconds'] as int? ?? 60;
  }

  static Future<void> setInterval(int seconds) async {
    final settings = await _readSettings();
    settings['auto_reload_interval_seconds'] = seconds;
    await _writeSettings(settings);
  }
} 