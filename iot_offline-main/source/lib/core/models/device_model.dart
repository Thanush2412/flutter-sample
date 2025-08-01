import 'dart:convert';

class DeviceModel {
  final String name;
  final String ip;
  final String status;
  final String type;
  final String location;
  final String lastActive;
  final String firmware;
  final int signalStrength;
  final String mac;
  final Map<String, dynamic> analytics;
  final List<Map<String, dynamic>> history;

  DeviceModel({
    required this.name,
    required this.ip,
    required this.status,
    required this.type,
    required this.location,
    required this.lastActive,
    required this.firmware,
    required this.signalStrength,
    required this.mac,
    required this.analytics,
    required this.history,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'ip': ip,
    'status': status,
    'type': type,
    'location': location,
    'lastActive': lastActive,
    'firmware': firmware,
    'signalStrength': signalStrength,
    'mac': mac,
    'analytics': analytics,
    'history': history,
  };

  factory DeviceModel.fromJson(Map<String, dynamic> json) => DeviceModel(
    name: json['name'] as String,
    ip: json['ip'] as String,
    status: json['status'] as String,
    type: json['type'] as String,
    location: json['location'] as String,
    lastActive: json['lastActive'] as String,
    firmware: json['firmware'] as String,
    signalStrength: json['signalStrength'] as int,
    mac: json['mac'] as String,
    analytics: json['analytics'] as Map<String, dynamic>,
    history: (json['history'] as List).cast<Map<String, dynamic>>(),
  );

  static List<DeviceModel> listFromJson(List<dynamic> list) {
    return list.map((json) => DeviceModel.fromJson(json)).toList();
  }

  static String encode(List<DeviceModel> devices) => json.encode(
    devices.map((device) => device.toJson()).toList(),
  );

  static List<DeviceModel> decode(String devices) =>
    (json.decode(devices) as List<dynamic>)
      .map<DeviceModel>((item) => DeviceModel.fromJson(item))
      .toList();
} 