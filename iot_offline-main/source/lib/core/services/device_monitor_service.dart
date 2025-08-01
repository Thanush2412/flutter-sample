import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/device_model.dart';
import 'notification_service.dart';

class DeviceMonitorService {
  static final DeviceMonitorService _instance = DeviceMonitorService._internal();
  factory DeviceMonitorService() => _instance;
  DeviceMonitorService._internal();

  final NotificationService _notificationService = NotificationService();
  Timer? _monitorTimer;
  final Map<String, bool> _previousAlarmStates = {};

  // Start monitoring devices in the foreground
  void startMonitoring(List<DeviceModel> devices) {
    // Cancel any existing timer
    stopMonitoring();

    // Check devices every 30 seconds when app is in foreground
    _monitorTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      _checkDevices(devices);
    });

    print('Device monitoring started for ${devices.length} devices');
  }

  // Stop monitoring
  void stopMonitoring() {
    _monitorTimer?.cancel();
    _monitorTimer = null;
    print('Device monitoring stopped');
  }

  // Check all devices for alarms
  Future<void> _checkDevices(List<DeviceModel> devices) async {
    for (final device in devices) {
      try {
        final hasAlarm = await _checkDeviceAlarm(device.ip);
        
        // Only notify if the alarm state has changed from false to true
        final previousState = _previousAlarmStates[device.ip] ?? false;
        if (hasAlarm && !previousState) {
          await _notificationService.showNotification(
            'Alarm on ${device.name}',
            'Device at ${device.ip} has triggered an alarm',
          );
        }
        
        // Update the previous state
        _previousAlarmStates[device.ip] = hasAlarm;
      } catch (e) {
        print('Error checking device ${device.ip}: $e');
      }
    }
  }

  // Check a single device for alarm
  Future<bool> _checkDeviceAlarm(String ip) async {
    try {
      // First check the /live endpoint
      final liveResponse = await http.get(
        Uri.parse('http://$ip/live'),
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 5));
      
      if (liveResponse.statusCode == 200) {
        final liveData = json.decode(liveResponse.body);
        
        // Check if header.alarm field exists and is set to 1
        if (liveData != null && 
            liveData is Map && 
            liveData.containsKey('header') && 
            liveData['header'] is Map && 
            liveData['header'].containsKey('alarm')) {
          
          if (liveData['header']['alarm'] == 1) {
            // If alarm is 1, check the status endpoint for more details
            final statusResponse = await http.get(
              Uri.parse('http://$ip/status'),
              headers: {'Accept': 'application/json'},
            ).timeout(const Duration(seconds: 5));
            
            if (statusResponse.statusCode == 200) {
              final statusData = json.decode(statusResponse.body);
              print('Device $ip status: $statusData');
              return true; // Alarm is active
            }
          }
        }
      }
      return false; // No alarm detected
    } catch (e) {
      print('Error checking device alarm: $e');
      return false;
    }
  }

  // Method to manually check a device and return alarm details
  Future<Map<String, dynamic>?> checkDeviceStatus(String ip) async {
    try {
      // First check if device is reachable via /live endpoint
      final liveResponse = await http.get(
        Uri.parse('http://$ip/live'),
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 5));
      
      if (liveResponse.statusCode == 200) {
        final liveData = json.decode(liveResponse.body);
        
        // Check if header field exists
        if (liveData != null && liveData is Map) {
          // Get more detailed status
          final statusResponse = await http.get(
            Uri.parse('http://$ip/status'),
            headers: {'Accept': 'application/json'},
          ).timeout(const Duration(seconds: 5));
          
          if (statusResponse.statusCode == 200) {
            final statusData = json.decode(statusResponse.body);
            return {
              'live': liveData,
              'status': statusData,
              'hasAlarm': liveData.containsKey('header') && 
                         liveData['header'] is Map && 
                         liveData['header'].containsKey('alarm') && 
                         liveData['header']['alarm'] == 1,
            };
          }
        }
        
        // Return just the live data if status endpoint failed
        return {
          'live': liveData,
          'hasAlarm': liveData.containsKey('header') && 
                     liveData['header'] is Map && 
                     liveData['header'].containsKey('alarm') && 
                     liveData['header']['alarm'] == 1,
        };
      }
      return null; // Device not reachable
    } catch (e) {
      print('Error checking device status: $e');
      return null;
    }
  }
}