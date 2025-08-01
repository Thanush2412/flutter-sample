// Stub implementation for Windows platform
// This file is used when building for Windows to avoid ATL dependencies

// Stub class to mimic FlutterLocalNotificationsPlugin
class FlutterLocalNotificationsPlugin {
  Future<void> initialize(InitializationSettings settings, {Function? onDidReceiveNotificationResponse}) async {
    print('Stub notification initialize called on Windows');
    return;
  }

  Future<void> show(int id, String title, String body, NotificationDetails details, {String? payload}) async {
    print('Stub notification show called on Windows: $title - $body');
    return;
  }
}

// Stub classes to mimic flutter_local_notifications types
class InitializationSettings {
  final AndroidInitializationSettings? android;
  final DarwinInitializationSettings? iOS;

  const InitializationSettings({this.android, this.iOS});
}

class AndroidInitializationSettings {
  final String? foregroundServiceNotificationId;

  const AndroidInitializationSettings(String defaultIcon, {this.foregroundServiceNotificationId});
}

class DarwinInitializationSettings {
  const DarwinInitializationSettings();
}

class NotificationDetails {
  final AndroidNotificationDetails? android;

  const NotificationDetails({this.android});
}

class AndroidNotificationDetails {
  final String channelId;
  final String channelName;
  final String? channelDescription;
  final Importance importance;
  final Priority priority;

  const AndroidNotificationDetails(
    this.channelId,
    this.channelName,
    {this.channelDescription,
    this.importance = Importance.defaultImportance,
    this.priority = Priority.defaultPriority});
}

enum Importance {
  none,
  min,
  low,
  defaultImportance,
  high,
  max
}

enum Priority {
  min,
  low,
  defaultPriority,
  high,
  max
}

class NotificationResponse {
  final String? payload;
  
  const NotificationResponse({this.payload});
}