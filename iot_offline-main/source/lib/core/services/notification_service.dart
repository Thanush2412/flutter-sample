import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:io' show Platform;
// Conditionally import flutter_local_notifications
// This prevents Windows build issues with ATL dependencies
import 'package:http/http.dart' as http;
import 'package:workmanager/workmanager.dart';
import '../../main.dart';

// Import flutter_local_notifications only on non-Windows platforms
// to avoid Windows build issues with ATL dependencies
import 'notification_platform.dart' if (dart.library.io) 'notification_platform_io.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  FlutterLocalNotificationsPlugin? _flutterLocalNotificationsPlugin;

  Future<void> initialize() async {
    if (!kIsWeb && !Platform.isWindows) {
      _flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
      try {
        // Initialize local notifications
        const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@mipmap/ic_launcher');
        const DarwinInitializationSettings initializationSettingsIOS =
            DarwinInitializationSettings();
        const InitializationSettings initializationSettings = InitializationSettings(
          android: initializationSettingsAndroid,
          iOS: initializationSettingsIOS,
        );

        await _flutterLocalNotificationsPlugin!.initialize(
          initializationSettings,
          onDidReceiveNotificationResponse: (NotificationResponse response) {
            // Handle notification tap
            print('Notification tapped: ${response.payload}');
          },
        );
      } catch (e) {
        print('Error initializing notification service: $e');
      }
    } else {
      print('Skipping notification service initialization on Windows.');
    }

    try {

      // Initialize workmanager for background tasks
      if (!kIsWeb && !Platform.isWindows) {
        await Workmanager().initialize(
          callbackDispatcher,
          isInDebugMode: true,
        ).catchError((error) {
          print('Error initializing Workmanager: $error');
          // Try to recover from initialization error
          return Future.value(true);
        });
      } else {
        print('Skipping Workmanager initialization on Windows.');
      }
    }
  }

  // Register background task
  Future<void> registerBackgroundTask() async {
    try {
      await Workmanager().registerPeriodicTask(
        'deviceAlarmMonitor',
        'checkDeviceAlarms',
        frequency: const Duration(minutes: 15),
        constraints: Constraints(
          networkType: NetworkType.connected,
        ),
        existingWorkPolicy: ExistingWorkPolicy.replace,
      ).catchError((error) {
        print('Error registering background task: $error');
        return Future.value(true);
      });
    } catch (e) {
      print('Exception registering background task: $e');
    }
  }

  // Show notification
  Future<void> showNotification(String title, String body) async {
    if (!kIsWeb && !Platform.isWindows) {
      const AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
        'device_alarms_channel',
        'Device Alarms',
        channelDescription: 'Notifications for device alarms',
        importance: Importance.high,
        priority: Priority.high,
      );
      const NotificationDetails platformChannelSpecifics =
          NotificationDetails(android: androidPlatformChannelSpecifics);

      await _flutterLocalNotificationsPlugin?.show(
        0,
        title,
        body,
        platformChannelSpecifics,
      );
    } else {
      print('Skipping showNotification on Windows.');
    }
  }
  }

  // Check device alarm status
  static Future<bool> checkDeviceAlarm(String ip) async {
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
}

// This is the callback function that will be executed in the background
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    // Initialize notifications for background task
    if (!kIsWeb && !Platform.isWindows) {
      final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
          FlutterLocalNotificationsPlugin();
          
      try {
        const AndroidInitializationSettings initializationSettingsAndroid =
            AndroidInitializationSettings('mipmap/ic_launcher');
        const DarwinInitializationSettings initializationSettingsIOS =
            DarwinInitializationSettings();
        const InitializationSettings initializationSettings = InitializationSettings(
          android: initializationSettingsAndroid,
          iOS: initializationSettingsIOS,
        );
        
        await flutterLocalNotificationsPlugin.initialize(initializationSettings);
      } catch (e) {
        print('Error initializing notifications in background task: $e');
        // Continue execution even if notification initialization fails
      }
      
      const AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
        'device_alarms_channel',
        'Device Alarms',
        channelDescription: 'Notifications for device alarms',
        importance: Importance.high,
        priority: Priority.high,
      );
      const NotificationDetails platformChannelSpecifics =
          NotificationDetails(android: androidPlatformChannelSpecifics);

      // Get the list of devices to check
      // In a real app, you would load this from shared preferences or a database
      // For simplicity, we'll just check a hardcoded IP address
      const deviceIp = '192.168.1.100'; // Replace with actual device IP
      
      try {
        final hasAlarm = await NotificationService.checkDeviceAlarm(deviceIp);
        
        if (hasAlarm) {
          await flutterLocalNotificationsPlugin.show(
            0,
            'Device Alarm',
          'An alarm has been triggered on your device',
          platformChannelSpecifics,
        );
      }
    } catch (e) {
      print('Error checking device alarm in background task: $e');
    }
    } else {
      print('Skipping background task notification on Windows.');
    }
    }
        );
      }
      
      return true;
    } catch (e) {
      print('Error in background task: $e');
      return false;
    }
  });
}