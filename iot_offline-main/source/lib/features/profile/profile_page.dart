import 'package:flutter/material.dart';
import 'package:clay_containers/clay_containers.dart';
import 'package:fl_chart/fl_chart.dart';
import 'dart:ui';
import '../../core/services/device_service.dart';
import '../../core/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:file_picker/file_picker.dart';
import 'package:permission_handler/permission_handler.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  // Move the static callback here so it is accessible from other files
  static void Function(int seconds)? onIntervalChanged;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  String filter = 'all';
  String typeFilter = 'all';
  List<String> selectedDevices = [];
  bool comparisonMode = false;
  String? _dataFilePath;
  final ScrollController _scrollController = ScrollController();
  double _scrollOffset = 0;

  int _currentIntervalSeconds = 60; // <-- Add this for interval state

  @override
  void initState() {
    super.initState();
    _fetchDataFilePath();
    _scrollController.addListener(() {
      setState(() {
        _scrollOffset = _scrollController.offset;
      });
    });
    _loadIntervalFromSettings();
  }

  Future<void> _requestStoragePermissions() async {
    print('[Profile] Requesting storage permissions...');
    
    // Request storage permissions
    var status = await Permission.storage.status;
    print('[Profile] Initial storage permission status: $status');
    
    if (!status.isGranted) {
      status = await Permission.storage.request();
      print('[Profile] Storage permission request result: $status');
    }
    
    // For Android 11+ (API 30+), also request manage external storage
    if (status.isGranted) {
      var manageStatus = await Permission.manageExternalStorage.status;
      print('[Profile] Manage external storage status: $manageStatus');
      
      if (!manageStatus.isGranted) {
        manageStatus = await Permission.manageExternalStorage.request();
        print('[Profile] Manage external storage request result: $manageStatus');
      }
    }
    
    // Also request location permission as it might be needed for file access
    var locationStatus = await Permission.location.status;
    if (!locationStatus.isGranted) {
      await Permission.location.request();
    }
    
    print('[Profile] Final storage permission status: ${await Permission.storage.status}');
    print('[Profile] Final manage external storage status: ${await Permission.manageExternalStorage.status}');
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchDataFilePath() async {
    final path = await DeviceService.getDataFilePath();
    setState(() {
      _dataFilePath = path;
    });
  }

  Future<void> _loadIntervalFromSettings() async {
    final seconds = await SettingsService.getInterval();
    setState(() {
      _currentIntervalSeconds = seconds;
    });
    print('[Profile] Loaded interval from JSON: $_currentIntervalSeconds seconds');
  }

  final List<Map<String, dynamic>> allDevices = [
    {"name": "ESP32 Sensor", "ip": "192.168.1.101", "status": "online", "type": "sensor", "analytics": {"temperature": 24.5, "humidity": 60}, "owner": "user"},
    {"name": "Raspberry Pi", "ip": "192.168.1.102", "status": "online", "type": "gateway", "analytics": {"cpu": 32, "ram": 58}, "owner": "user"},
    {"name": "Smart Plug", "ip": "192.168.1.103", "status": "offline", "type": "plug", "analytics": {"power": 0}},
    {"name": "Temp Sensor", "ip": "192.168.1.104", "status": "online", "type": "sensor", "analytics": {"temperature": 22.1}},
    {"name": "Light Bulb", "ip": "192.168.1.105", "status": "offline", "type": "bulb", "analytics": {"power": 0}},
    {"name": "Door Lock", "ip": "192.168.1.106", "status": "online", "type": "lock", "analytics": {"locked": true}},
    {"name": "Camera", "ip": "192.168.1.107", "status": "online", "type": "camera", "analytics": {"motion": false}},
    {"name": "Humidity Sensor", "ip": "192.168.1.108", "status": "offline", "type": "sensor", "analytics": {"humidity": 0}},
    {"name": "Smart Switch", "ip": "192.168.1.109", "status": "online", "type": "switch", "analytics": {"state": "on"}},
    {"name": "Thermostat", "ip": "192.168.1.110", "status": "offline", "type": "thermostat", "analytics": {"temperature": 0}},
  ];

  @override
  Widget build(BuildContext context) {
    final Color baseColor = const Color(0xFF111111);
    final Color cardColor = const Color(0xFF181818);
    final Color textColor = Colors.white;
    final Color subTextColor = Colors.white70;

    return Scaffold(
      backgroundColor: baseColor,
      // Remove the AppBar and use a custom glassy header
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => Stack(
            children: [
              SingleChildScrollView(
                controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                        const SizedBox(height: 64), // Space for the glassy header
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                      child: ClayContainer(
                        color: cardColor,
                        spread: 2,
                        depth: 12,
                        borderRadius: 24,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                          child: Column(
                            children: [
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  Container(
                                    width: 80,
                                    height: 80,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(
                                        colors: [Colors.blueAccent.withOpacity(0.3), Colors.blueGrey.withOpacity(0.2)],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.blueAccent.withOpacity(0.2),
                                          blurRadius: 18,
                                          spreadRadius: 1,
                                        ),
                                      ],
                                    ),
                                  ),
                                  CircleAvatar(
                                    radius: 32,
                                    backgroundColor: Colors.transparent,
                                    child: Icon(Icons.person, size: 38, color: textColor),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'User Name',
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'user@example.com',
                                style: TextStyle(
                                  color: subTextColor,
                                  fontSize: 15,
                                  letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                      child: ClayContainer(
                        color: cardColor,
                        spread: 2,
                        depth: 12,
                        borderRadius: 24,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8.0, vertical: 4),
                                child: Text(
                                  'Settings',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              _modernListTile(
                                icon: Icons.palette,
                                label: 'Theme',
                                onTap: () => _showThemeDialog(context),
                              ),
                              _modernDivider(),
                              _modernListTile(
                                icon: Icons.notifications,
                                label: 'Notifications',
                                onTap: () => _showNotificationsDialog(context),
                              ),
                                  _modernDivider(),
                                  _modernListTile(
                                    icon: Icons.timer,
                                    label: 'Auto-Reload Interval',
                                    trailing: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: Colors.blueAccent.withOpacity(0.18),
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      child: Text(
                                        _getIntervalLabel(),
                                        style: const TextStyle(
                                          color: Colors.blueAccent,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          letterSpacing: 0.2,
                                        ),
                                      ),
                                    ),
                                    onTap: _showIntervalDialog,
                                  ),
                                  _modernDivider(),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                      child: ClayContainer(
                        color: cardColor,
                        spread: 2,
                        depth: 12,
                        borderRadius: 24,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8.0, vertical: 4),
                                child: Text(
                                  'App Info',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              _modernListTile(
                                icon: Icons.info_outline,
                                label: 'App Version',
                                trailing: Text('1.1.0v', style: TextStyle(color: subTextColor)),
                              ),
                                  _modernDivider(),
                                  _modernListTile(
                                    icon: Icons.folder,
                                    label: 'Data File Path',
                                    trailing: _dataFilePath != null
                                        ? SizedBox(
                                            width: 180,
                                            child: Text(
                                              _dataFilePath!,
                                              style: TextStyle(color: subTextColor, fontSize: 12),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          )
                                        : const SizedBox(width: 180, child: Text('Loading...', style: TextStyle(color: Colors.white38, fontSize: 12))),
                                    onTap: _showDataPathDialog,
                                  ),
                              _modernDivider(),
                              _modernListTile(
                                icon: Icons.help_outline,
                                label: 'About',
                                onTap: () => _showAboutDialog(context),
                              ),
                              _modernDivider(),
                              _modernListTile(
                                icon: Icons.support_agent,
                                label: 'Support',
                                onTap: () => _showSupportDialog(context),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
              ),
              // Header: always show text, glassy effect only when scrolled
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _scrollOffset > 0
                    ? Container(
                        height: 64,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.08),
                          borderRadius: const BorderRadius.only(
                            bottomLeft: Radius.circular(24),
                            bottomRight: Radius.circular(24),
                          ),
                        ),
                        child: ClipRRect(
                          borderRadius: const BorderRadius.only(
                            bottomLeft: Radius.circular(24),
                            bottomRight: Radius.circular(24),
                          ),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 12.0),
                                child: Text(
                                  'Profile',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.95),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 22,
                                    letterSpacing: 0.5,
                                    shadows: [
                                      Shadow(
                                        color: Colors.black.withOpacity(0.18),
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                    : Container(
                        height: 64,
                        alignment: Alignment.center,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12.0),
                          child: Text(
                            'Profile',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.95),
                              fontWeight: FontWeight.bold,
                              fontSize: 22,
                              letterSpacing: 0.5,
                              shadows: [
                                Shadow(
                                  color: Colors.black.withOpacity(0.18),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconForType(String type) {
    switch (type) {
      case 'sensor':
        return Icons.sensors;
      case 'gateway':
        return Icons.router;
      case 'plug':
        return Icons.power;
      case 'bulb':
        return Icons.lightbulb;
      case 'lock':
        return Icons.lock;
      case 'camera':
        return Icons.videocam;
      case 'switch':
        return Icons.toggle_on;
      case 'thermostat':
        return Icons.thermostat;
      default:
        return Icons.device_hub;
    }
  }

  Widget _deviceAnalyticsRow(Map<String, dynamic>? analytics) {
    if (analytics == null || analytics.isEmpty) {
      return const Text('No analytics', style: TextStyle(color: Colors.white38, fontSize: 12));
    }
    List<Widget> chips = [];
    analytics.forEach((key, value) {
      IconData icon;
      String label;
      Color color = Colors.blueAccent;
      switch (key) {
        case 'temperature':
          icon = Icons.thermostat;
          label = '$value°C';
          color = Colors.orangeAccent;
          break;
        case 'humidity':
          icon = Icons.water_drop;
          label = '$value%';
          color = Colors.lightBlueAccent;
          break;
        case 'power':
          icon = Icons.flash_on;
          label = '$value W';
          color = Colors.yellowAccent;
          break;
        case 'cpu':
          icon = Icons.memory;
          label = '$value% CPU';
          color = Colors.purpleAccent;
          break;
        case 'ram':
          icon = Icons.sd_storage;
          label = '$value% RAM';
          color = Colors.pinkAccent;
          break;
        case 'locked':
          icon = value ? Icons.lock : Icons.lock_open;
          label = value ? 'Locked' : 'Unlocked';
          color = value ? Colors.green : Colors.red;
          break;
        case 'motion':
          icon = Icons.directions_run;
          label = value ? 'Motion' : 'No motion';
          color = value ? Colors.red : Colors.green;
          break;
        case 'state':
          icon = value == 'on' ? Icons.toggle_on : Icons.toggle_off;
          label = value == 'on' ? 'On' : 'Off';
          color = value == 'on' ? Colors.green : Colors.grey;
          break;
        default:
          icon = Icons.analytics;
          label = '$key: $value';
      }
      chips.add(Padding(
        padding: const EdgeInsets.only(right: 8.0),
        child: Chip(
          backgroundColor: color.withOpacity(0.15),
          avatar: Icon(icon, color: color, size: 18),
          label: Text(label, style: TextStyle(color: color, fontSize: 13)),
        ),
      ));
    });
    return Wrap(children: chips);
  }

  List<Widget> _buildComparisonCharts(List<Map<String, dynamic>> selected) {
    if (selected.isEmpty) return [];
    final keys = <String>{};
    for (var d in selected) {
      if (d['analytics'] != null) keys.addAll(d['analytics'].keys);
    }
    List<Widget> charts = [];
    for (var key in keys) {
      final values = selected.map((d) => d['analytics'][key]).whereType<num>().toList();
      if (values.length < 2) continue;
      charts.add(
        SizedBox(
          height: 180,
          child: BarChart(
            BarChartData(
              barGroups: List.generate(selected.length, (i) {
                final d = selected[i];
                final v = d['analytics'][key] is num ? d['analytics'][key].toDouble() : 0.0;
                return BarChartGroupData(x: i, barRods: [BarChartRodData(toY: v, color: Colors.blueAccent)]);
              }),
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (i, meta) => Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Text(selected[i.toInt()]['name'], style: const TextStyle(color: Colors.white, fontSize: 12)),
                    ),
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              gridData: FlGridData(show: false),
            ),
          ),
        ),
      );
      charts.add(
        SizedBox(
          height: 120,
          child: LineChart(
            LineChartData(
              lineBarsData: [
                LineChartBarData(
                  spots: List.generate(selected.length, (i) {
                    final v = selected[i]['analytics'][key] is num ? selected[i]['analytics'][key].toDouble() : 0.0;
                    return FlSpot(i.toDouble(), v);
                  }),
                  isCurved: true,
                  color: Colors.orangeAccent,
                  barWidth: 2.5,
                  dotData: FlDotData(
                    show: true,
                    getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                      radius: 5,
                      color: Colors.blueAccent,
                      strokeWidth: 2,
                      strokeColor: Colors.white,
                    ),
                  ),
                ),
              ],
              titlesData: FlTitlesData(
                leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (i, meta) => Padding(
                      padding: const EdgeInsets.only(top: 8.0),
                      child: Text(selected[i.toInt()]['name'], style: const TextStyle(color: Colors.white, fontSize: 12)),
                    ),
                  ),
                ),
              ),
              borderData: FlBorderData(show: false),
              gridData: FlGridData(show: false),
            ),
          ),
        ),
      );
      final total = values.fold<num>(0, (a, b) => a + b);
      if (total > 0) {
        charts.add(
          SizedBox(
            height: 120,
            child: PieChart(
              PieChartData(
                sections: List.generate(selected.length, (i) {
                  final v = selected[i]['analytics'][key] is num ? selected[i]['analytics'][key].toDouble() : 0.0;
                  return PieChartSectionData(
                    value: v,
                    color: Colors.primaries[i % Colors.primaries.length],
                    title: selected[i]['name'],
                    radius: 24,
                  );
                }),
                sectionsSpace: 2,
                centerSpaceRadius: 24,
              ),
            ),
          ),
        );
      }
      charts.add(const SizedBox(height: 16));
    }
    if (charts.isEmpty) {
      charts.add(const Text('No comparable analytics found.', style: TextStyle(color: Colors.white70)));
    }
    return charts;
  }

  Widget _modernListTile({required IconData icon, required String label, Widget? trailing, VoidCallback? onTap}) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8), // Increased vertical padding for more space
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              decoration: BoxDecoration(
                color: Colors.blueAccent, // Solid blue background for icon
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.blueAccent.withOpacity(0.18),
                    blurRadius: 8,
                    offset: Offset(0, 4),
                ),
                ],
              ),
              padding: const EdgeInsets.all(6),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            if (trailing != null) trailing,
          ],
        ),
      ),
    );
  }

  Widget _modernDivider() => const Divider(
    color: Color(0xFF2A2A2A), // More visible, modern divider
    thickness: 1.2,
    height: 0,
    indent: 16,
    endIndent: 16,
  );

  void _showChangePasswordDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: const Text('Change Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            TextField(obscureText: true, decoration: InputDecoration(labelText: 'Current Password')),
            TextField(obscureText: true, decoration: InputDecoration(labelText: 'New Password')),
            TextField(obscureText: true, decoration: InputDecoration(labelText: 'Confirm New Password')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Change'),
          ),
        ],
      ),
    );
  }

  void _showThemeDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: const Text('Select Theme'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: const Text('Light'), leading: const Icon(Icons.light_mode), onTap: () => Navigator.pop(context)),
            ListTile(title: const Text('Dark'), leading: const Icon(Icons.dark_mode), onTap: () => Navigator.pop(context)),
            ListTile(title: const Text('System'), leading: const Icon(Icons.brightness_auto), onTap: () => Navigator.pop(context)),
          ],
        ),
      ),
    );
  }

  void _showNotificationsDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: const Text('Notifications'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              value: true,
              onChanged: (_) {},
              title: const Text('Enable Notifications'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: const Text('About'),
        content: const Text('IoT Dashboard App\nVersion 1.1.0v\n© 2024 Your Company'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showSupportDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: const Text('Support'),
        content: const Text('For support, contact support@example.com'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String _getIntervalLabel() {
    final seconds = _currentIntervalSeconds;
    if (seconds < 60) return '${seconds}s';
    if (seconds % 60 == 0) return '${seconds ~/ 60} min';
    return '${seconds ~/ 60} min ${seconds % 60}s';
  }

  void _showIntervalDialog() {
    final presetOptions = [30, 60, 120, 300];
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateDialog) {
          int tempSelected = _currentIntervalSeconds;
          bool isCustom = !presetOptions.contains(tempSelected);
          String customLabel = isCustom ? 'Custom (${_getIntervalLabel()})' : 'Custom...';
          return AlertDialog(
            backgroundColor: const Color(0xFF181818),
            title: const Text('Select Auto-Reload Interval', style: TextStyle(color: Colors.white)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ...presetOptions.map((seconds) => RadioListTile<int>(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  value: seconds,
                  groupValue: tempSelected,
                  onChanged: (val) async {
                    setState(() {
                      _currentIntervalSeconds = seconds;
                    });
                    await SettingsService.setInterval(seconds);
                    print('[Profile] Saved interval to JSON: $seconds seconds');
                    if (ProfilePage.onIntervalChanged != null) ProfilePage.onIntervalChanged!(seconds);
                    Navigator.pop(context);
                  },
                  activeColor: Color(0xFF00D1FF),
                  title: Text(_intervalLabelFor(seconds), style: const TextStyle(color: Colors.white)),
                )),
                RadioListTile<int>(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  value: -1,
                  groupValue: isCustom ? -1 : tempSelected,
                  onChanged: (val) async {
                    int? custom = await _showCustomIntervalDialogDialog();
                    if (custom != null && custom > 0) {
                      setState(() {
                        _currentIntervalSeconds = custom;
                      });
                      await SettingsService.setInterval(custom);
                      print('[Profile] Saved interval to JSON: $custom seconds');
                      if (ProfilePage.onIntervalChanged != null) ProfilePage.onIntervalChanged!(custom);
                    }
                  },
                  activeColor: Color(0xFF00D1FF),
                  title: Text(customLabel, style: const TextStyle(color: Colors.white)),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _intervalLabelFor(int seconds) {
    if (seconds < 60) return '${seconds}s';
    if (seconds % 60 == 0) return '${seconds ~/ 60} min';
    return '${seconds ~/ 60} min ${seconds % 60}s';
  }

  Future<int?> _showCustomIntervalDialogDialog() async {
    int customMinutes = 0;
    int customSeconds = 0;
    FixedExtentScrollController minController = FixedExtentScrollController();
    FixedExtentScrollController secController = FixedExtentScrollController();
    return await showModalBottomSheet<int>(
      context: context,
      backgroundColor: const Color(0xFF181818),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Custom Interval', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Minutes picker
                    SizedBox(
                      width: 80,
                      height: 120,
                      child: ListWheelScrollView.useDelegate(
                        controller: minController,
                        itemExtent: 36,
                        diameterRatio: 1.2,
                        perspective: 0.003,
                        physics: const FixedExtentScrollPhysics(),
                        onSelectedItemChanged: (i) => setState(() => customMinutes = i),
                        childDelegate: ListWheelChildBuilderDelegate(
                          builder: (context, i) => Center(
                            child: Text(
                              '$i min',
                              style: TextStyle(
                                color: i == customMinutes ? Color(0xFF00D1FF) : Colors.white38,
                                fontSize: 18,
                                fontWeight: i == customMinutes ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ),
                          childCount: 60,
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                    // Seconds picker
                    SizedBox(
                      width: 80,
                      height: 120,
                      child: ListWheelScrollView.useDelegate(
                        controller: secController,
                        itemExtent: 36,
                        diameterRatio: 1.2,
                        perspective: 0.003,
                        physics: const FixedExtentScrollPhysics(),
                        onSelectedItemChanged: (i) => setState(() => customSeconds = i),
                        childDelegate: ListWheelChildBuilderDelegate(
                          builder: (context, i) => Center(
                            child: Text(
                              '$i s',
                              style: TextStyle(
                                color: i == customSeconds ? Color(0xFF00D1FF) : Colors.white38,
                                fontSize: 18,
                                fontWeight: i == customSeconds ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                          ),
                          childCount: 60,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blueAccent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                    textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  onPressed: () {
                    final total = customMinutes * 60 + customSeconds;
                    if (total > 0) {
                      Navigator.pop(context, total);
                    }
                  },
                  child: const Text('Set'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showDataPathDialog() async {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.08),
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.18),
                    blurRadius: 32,
                    offset: const Offset(0, 12),
                  ),
                ],
                border: Border.all(color: Colors.white.withOpacity(0.10)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Select Data Directory',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 22,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Choose a directory where your device data will be stored:',
                          style: TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w400),
                        ),
                        const SizedBox(height: 20),
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () async {
                              try {
                                await _requestStoragePermissions();
                                print('[Profile] Opening file picker (from folder row)...');
                                final result = await FilePicker.platform.getDirectoryPath(
                                  dialogTitle: 'Select Data Directory',
                                  initialDirectory: _dataFilePath,
                                  lockParentWindow: true,
                                );
                                print('[Profile] File picker result: $result');
                                if (result != null && result.isNotEmpty) {
                                  await DeviceService.setDataFilePath(result);
                                  setState(() {
                                    _dataFilePath = result;
                                  });
                                  print('[Profile] Data file path changed to: $result');
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Data directory set to: $result'),
                                        backgroundColor: Colors.green,
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                  Navigator.pop(context);
                                } else {
                                  print('[Profile] No directory selected or empty result');
                                }
                              } catch (e) {
                                print('[Profile] File picker error: $e');
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Failed to open file picker: $e'),
                                      backgroundColor: Colors.red,
                                      duration: const Duration(seconds: 3),
                                    ),
                                  );
                                }
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.10),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.folder, color: Colors.blueAccent, size: 26),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Text(
                                      _dataFilePath ?? 'Default app storage',
                                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(Icons.touch_app, color: Colors.white38, size: 20),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Tap above to choose a custom location',
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Divider(color: Colors.white24, height: 1, thickness: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (_dataFilePath != null)
                          TextButton(
                            onPressed: () async {
                              await DeviceService.setDataFilePath('');
                              setState(() {
                                _dataFilePath = null;
                              });
                              print('[Profile] Data file path reset to default');
                              Navigator.pop(context);
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.orange,
                              textStyle: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            child: const Text('Reset to Default'),
                          )
                        else
                          const SizedBox.shrink(),
                        Row(
                          children: [
                            OutlinedButton(
                              onPressed: () => Navigator.pop(context),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white70,
                                side: const BorderSide(color: Colors.white24),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                              ),
                              child: const Text('Cancel'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
} 