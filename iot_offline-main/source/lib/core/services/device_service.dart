import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/device_model.dart';
import 'package:http/http.dart' as http;

class DeviceService {
  static const String _devicesFileName = 'data.json';
  static const String _favoritesFileName = 'favorites.json';
  static const String _deletedFileName = 'deleted_devices.json';
  static const String _comparisonFileName = 'comparison.json';
  
  // Custom data path support
  static String? _customDataPath;
  static const String _customPathKey = 'custom_data_path';

  // Singleton pattern
  static final DeviceService _instance = DeviceService._internal();
  factory DeviceService() => _instance;
  DeviceService._internal();

  Future<String> get _localPath async {
    // Use custom path if set, otherwise use default
    if (_customDataPath != null) {
      final customDir = Directory(_customDataPath!);
      if (!await customDir.exists()) {
        await customDir.create(recursive: true);
      }
      return _customDataPath!;
    }
    
    final directory = await getApplicationDocumentsDirectory();
    final storageDir = Directory('${directory.path}${Platform.pathSeparator}storage');
    if (!await storageDir.exists()) {
      await storageDir.create(recursive: true);
    }
    return storageDir.path;
  }

  Future<File> _getFile(String fileName) async {
    final path = await _localPath;
    return File('$path${Platform.pathSeparator}$fileName');
  }

  // Set custom data path
  static Future<void> setDataFilePath(String path) async {
    _customDataPath = path;
    // Save to SharedPreferences for persistence
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_customPathKey, path);
    print('[DeviceService] Custom data path set to: $path');
  }

  // Get current data path (custom or default)
  static Future<String> getDataFilePath() async {
    if (_customDataPath != null) {
      return _customDataPath!;
    }
    
    // Try to load custom path from SharedPreferences
    final prefs = await SharedPreferences.getInstance();
    final savedPath = prefs.getString(_customPathKey);
    if (savedPath != null) {
      _customDataPath = savedPath;
      return savedPath;
    }
    
    // Return default path
    final service = DeviceService();
    final file = await service._getFile(_devicesFileName);
    return file.path;
  }

  // Load custom path on initialization
  static Future<void> loadCustomPath() async {
    final prefs = await SharedPreferences.getInstance();
    _customDataPath = prefs.getString(_customPathKey);
    if (_customDataPath != null) {
      print('[DeviceService] Loaded custom data path: $_customDataPath');
    }
  }

  Future<void> saveDevices(List<DeviceModel> devices) async {
    try {
      final file = await _getFile(_devicesFileName);
      print('[DeviceService] Saving devices to: ' + file.path);
      final data = devices.map((device) => device.toJson()).toList();
      await file.writeAsString(jsonEncode(data));
      // Print file contents after save
      final savedContents = await file.readAsString();
      print('[DeviceService] File contents after save:');
      print(savedContents);
    } catch (e) {
      print('[DeviceService] Error saving devices: $e');
      // Fallback to SharedPreferences if file operation fails
      final prefs = await SharedPreferences.getInstance();
      final data = devices.map((device) => device.toJson()).toList();
      await prefs.setString(_devicesFileName, jsonEncode(data));
    }
  }

  Future<List<DeviceModel>> loadDevices() async {
    try {
      final file = await _getFile(_devicesFileName);
      print('[DeviceService] Loading devices from: ' + file.path);
      if (await file.exists()) {
        final contents = await file.readAsString();
        print('[DeviceService] File contents on load:');
        print(contents);
        final List<dynamic> data = jsonDecode(contents);
        return data.map((json) => DeviceModel.fromJson(json)).toList();
      }
    } catch (e) {
      print('[DeviceService] Error loading devices: $e');
      // Try loading from SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      final String? data = prefs.getString(_devicesFileName);
      if (data != null) {
        final List<dynamic> jsonData = jsonDecode(data);
        return jsonData.map((json) => DeviceModel.fromJson(json)).toList();
      }
    }
    // Return empty list if no data found
    return [];
  }

  Future<void> saveFavorites(List<String> favorites) async {
    try {
      final file = await _getFile(_favoritesFileName);
      await file.writeAsString(jsonEncode(favorites));
    } catch (e) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_favoritesFileName, favorites);
    }
  }

  Future<List<String>> loadFavorites() async {
    try {
      final file = await _getFile(_favoritesFileName);
      if (await file.exists()) {
        final contents = await file.readAsString();
        final List<dynamic> data = jsonDecode(contents);
        return data.cast<String>();
      }
    } catch (e) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_favoritesFileName) ?? [];
    }
    return [];
  }

  Future<void> saveDeletedDevices(List<String> deletedDevices) async {
    try {
      final file = await _getFile(_deletedFileName);
      await file.writeAsString(jsonEncode(deletedDevices));
    } catch (e) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_deletedFileName, deletedDevices);
    }
  }

  Future<List<String>> loadDeletedDevices() async {
    try {
      final file = await _getFile(_deletedFileName);
      if (await file.exists()) {
        final contents = await file.readAsString();
        final List<dynamic> data = jsonDecode(contents);
        return data.cast<String>();
      }
    } catch (e) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_deletedFileName) ?? [];
    }
    return [];
  }

  Future<void> saveComparison(List<String> comparisonDevices) async {
    try {
      final file = await _getFile(_comparisonFileName);
      await file.writeAsString(jsonEncode(comparisonDevices));
    } catch (e) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_comparisonFileName, comparisonDevices);
    }
  }

  Future<List<String>> loadComparison() async {
    try {
      final file = await _getFile(_comparisonFileName);
      if (await file.exists()) {
        final contents = await file.readAsString();
        final List<dynamic> data = jsonDecode(contents);
        return data.cast<String>();
      }
    } catch (e) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(_comparisonFileName) ?? [];
    }
    return [];
  }

  // Add a new device
  Future<bool> addDevice(DeviceModel device) async {
    try {
      final devices = await loadDevices();
      // Remove any existing device with the same IP
      devices.removeWhere((d) => d.ip == device.ip);
      devices.add(device);
      print('[DeviceService] addDevice: saving to file...');
      await saveDevices(devices);
      return true;
    } catch (e) {
      return false;
    }
  }

  // Update a device
  Future<bool> updateDevice(DeviceModel device) async {
    try {
      final devices = await loadDevices();
      final index = devices.indexWhere((d) => d.ip == device.ip);
      if (index != -1) {
        devices[index] = device;
        print('[DeviceService] updateDevice: saving to file...');
        await saveDevices(devices);
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  // Delete a device
  Future<bool> deleteDevice(String ip) async {
    try {
      final devices = await loadDevices();
      final initialLength = devices.length;
      devices.removeWhere((d) => d.ip == ip);
      print('[DeviceService] deleteDevice: saving to file...');
      await saveDevices(devices);
      if (devices.length < initialLength) {
        final deletedDevices = await loadDeletedDevices();
        if (!deletedDevices.contains(ip)) {
          deletedDevices.add(ip);
          await saveDeletedDevices(deletedDevices);
        }
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  // Delete a device by name
  Future<bool> deleteDeviceByName(String name) async {
    try {
      final devices = await loadDevices();
      final initialLength = devices.length;
      devices.removeWhere((d) => d.name == name);
      print('[DeviceService] deleteDeviceByName: saving to file...');
      await saveDevices(devices);
      return devices.length < initialLength;
    } catch (e) {
      return false;
    }
  }

  /// Fetch device info from a given IP address using HTTP.
  /// Assumes the device exposes its info at http://<ip>/info in JSON format matching DeviceModel.
  Future<DeviceModel?> fetchDeviceInfo(String ip) async {
    try {
      final response = await http.get(Uri.parse('http://$ip/info'));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return DeviceModel.fromJson(data);
      }
    } catch (e) {
      // Handle error (device offline, wrong IP, etc.)
    }
    return null;
  }

  /// Fetch device info: details from /live, analytics from /data
  Future<DeviceModel?> fetchDeviceMerged(String ip, {void Function(String error)? onError}) async {
    Map<String, dynamic>? details;
    Map<String, dynamic>? analyticsData;
    // Fetch /live for device details
    try {
      final response = await http.get(Uri.parse('http://$ip/live')).timeout(const Duration(milliseconds: 1000));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map<String, dynamic>) {
          details = data;
        } else {
          onError?.call('Invalid JSON from /live');
          return null;
        }
      } else {
        onError?.call('HTTP ${response.statusCode} from /live');
        return null;
      }
    } catch (e) {
      onError?.call('Network error on /live: ${e.toString()}');
      return null;
    }
    // Fetch /data for analytics
    try {
      final response = await http.get(Uri.parse('http://$ip/data')).timeout(const Duration(milliseconds: 1000));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map<String, dynamic>) {
          analyticsData = data;
        }
      }
    } catch (_) {}
    // Merge analytics into details
    if (details != null) {
      details['analytics'] = analyticsData ?? {};
      if (!details.containsKey('history')) details['history'] = [];
      // Fill missing required fields with defaults if needed
      final requiredFields = [
        'name', 'ip', 'status', 'type', 'location', 'lastActive',
        'firmware', 'signalStrength', 'mac', 'analytics', 'history'
      ];
      for (final field in requiredFields) {
        if (!details.containsKey(field)) {
          // Provide some defaults
          switch (field) {
            case 'status': details['status'] = 'unknown'; break;
            case 'type': details['type'] = 'unknown'; break;
            case 'location': details['location'] = 'unknown'; break;
            case 'lastActive': details['lastActive'] = DateTime.now().toIso8601String(); break;
            case 'firmware': details['firmware'] = ''; break;
            case 'signalStrength': details['signalStrength'] = 0; break;
            case 'mac': details['mac'] = ''; break;
            case 'analytics': details['analytics'] = {}; break;
            case 'history': details['history'] = []; break;
            default: details[field] = '';
          }
        }
      }
      try {
        return DeviceModel.fromJson(details);
      } catch (e) {
        onError?.call('Failed to parse device: ${e.toString()}');
      }
    }
    return null;
  }
} 