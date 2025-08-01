import 'package:flutter/material.dart';
import 'package:clay_containers/clay_containers.dart';
import 'package:fl_chart/fl_chart.dart';
import 'dart:math';
import '../../widgets/custom_bottom_nav_bar.dart';
import '../scan/scan_page.dart';
import '../profile/profile_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../../core/models/device_model.dart';
import '../../core/services/device_service.dart';
import 'package:http/http.dart' as http;
import '../../core/theme/app_theme.dart';
import 'package:syncfusion_flutter_datagrid/datagrid.dart';
import 'package:json_table/json_table.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'dart:ui';
import '../../widgets/custom_segmented_control.dart';
import 'dart:async';
import '../../core/services/settings_service.dart';
import '../../widgets/custom_snackbar_overlay.dart';
import 'package:share_plus/share_plus.dart';
import 'package:graphic/graphic.dart' as graphic;

// Helper function to get icon for device type
IconData iconForType(String type) {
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

String formatLastActive(String? lastActive) {
  if (lastActive == null || lastActive.isEmpty) return '-';
  try {
    final last = DateTime.parse(lastActive);
    final now = DateTime.now();
    final diff = now.difference(last);
    if (diff.inSeconds < 60) {
      return 'a sec ago';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes} min ago';
    } else if (diff.inHours < 24) {
      return '${diff.inHours} hour${diff.inHours > 1 ? 's' : ''} ago';
    } else {
      return '${diff.inDays} day${diff.inDays > 1 ? 's' : ''} ago';
    }
  } catch (e) {
    return '-';
  }
}

class HomePage extends StatefulWidget {
  final List<DeviceModel> allDevices;

  const HomePage({
    super.key,
    required this.allDevices,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final DeviceService _deviceService = DeviceService();
  List<String> favorites = [];
  List<String> selectedDevices = [];
  List<String> deletedDevices = [];
  bool _initialized = false;
  int _selectedIndex = 0;
  bool comparisonMode = false;
  String filter = 'all';
  String typeFilter = 'all';
  String searchQuery = '';
  String sortBy = 'name';
  bool isAscending = true;
  String selectedGraph = 'Line';
  List<String> selectedAnalyticsKeys = [];
  List<DeviceModel> _devicesFromStorage = [];
  bool _isRefreshingAll = false;
  String? _dataFilePath;
  Set<String> selectedCardIps = {};
  bool get isSelectionMode => selectedCardIps.isNotEmpty;
  bool showCardLayout = true;

  // Auto-reload state
  Timer? _autoReloadTimer;
  bool _autoReloadEnabled = true;
  int _autoReloadIntervalSeconds = 60; // default 1 minute

  // Add scroll controllers for frozen column sync
  final ScrollController _leftColumnController = ScrollController();
  final ScrollController _rightTableController = ScrollController();

  // Add missing variables for analytics
  String _logFilter = 'day';
  List<String> selectedMetrics = [];
  int? touchedIndex;

  // Add a state variable to track first click:
  bool _isFirstClick = true;

  @override
  void initState() {
    super.initState();
    _requestWifiAccess();
    _loadData();
    _loadDevicesFromStorage();
    _getDataFilePath();
    _loadAutoReloadInterval();
    if (_autoReloadEnabled) _startAutoReload();
    // Wire up ProfilePage interval change callback
    ProfilePage.onIntervalChanged = updateAutoReloadInterval;
    // Sync scroll controllers
    _leftColumnController.addListener(() {
      if ((_rightTableController.hasClients && _rightTableController.offset != _leftColumnController.offset)) {
        _rightTableController.jumpTo(_leftColumnController.offset);
      }
    });
    _rightTableController.addListener(() {
      if ((_leftColumnController.hasClients && _leftColumnController.offset != _rightTableController.offset)) {
        _leftColumnController.jumpTo(_rightTableController.offset);
      }
    });
    _logFilter = 'day';
    selectedGraph = 'Line';
  }

  Future<void> _loadAutoReloadInterval() async {
    final seconds = await SettingsService.getInterval();
    setState(() {
      _autoReloadIntervalSeconds = seconds;
    });
    print('[AutoReload] Loaded interval from JSON: $_autoReloadIntervalSeconds seconds');
  }

  void _startAutoReload() {
    _autoReloadTimer?.cancel();
    _autoReloadTimer = Timer.periodic(Duration(seconds: _autoReloadIntervalSeconds), (timer) {
      print('[AutoReload] Triggered at ${DateTime.now()} (interval: $_autoReloadIntervalSeconds seconds)');
      _refreshAllDevices(showMessage: false);
    });
  }

  void _stopAutoReload() {
    _autoReloadTimer?.cancel();
  }

  void updateAutoReloadInterval(int seconds) {
    print('[AutoReload] Interval changed to $seconds seconds');
    setState(() {
      _autoReloadIntervalSeconds = seconds;
      if (_autoReloadEnabled) {
        _startAutoReload();
      }
    });
    SettingsService.setInterval(seconds);
    print('[AutoReload] Saved interval to JSON: $seconds seconds');
  }

  @override
  void dispose() {
    _autoReloadTimer?.cancel();
    _leftColumnController.dispose();
    _rightTableController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    final favorites = await _deviceService.loadFavorites();
    final deleted = await _deviceService.loadDeletedDevices();
    final comparison = await _deviceService.loadComparison();
    setState(() {
      this.favorites = favorites;
      this.deletedDevices = deleted;
      selectedDevices = comparison;
      _initialized = true;
    });
  }

  Future<void> _loadDevicesFromStorage() async {
    final devices = await _deviceService.loadDevices();
    if (mounted) {
      setState(() {
        _devicesFromStorage = devices;
      });
    }
  }

  Future<void> _getDataFilePath() async {
    final path = await DeviceService.getDataFilePath();
    setState(() {
      _dataFilePath = path;
    });
  }

  List<DeviceModel> _getSampleDevices() {
    return [];
  }

  Future<void> _saveFavorites() async {
    await _deviceService.saveFavorites(favorites);
    await _loadDevicesFromStorage();
  }

  Future<void> _saveComparison() async {
    await _deviceService.saveComparison(selectedDevices);
    await _loadDevicesFromStorage();
  }

  Future<void> _deleteDeviceAndSave(String ip) async {
    final success = await _deviceService.deleteDevice(ip);
    if (success) {
      await _loadDevicesFromStorage();
      if (mounted) {
        showScanSnackBar(
          'Device successfully removed',
          backgroundColor: Colors.green,
        );
      }
    } else {
      if (mounted) {
        showScanSnackBar(
          'Delete failed!',
          backgroundColor: Colors.red,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color baseColor = const Color(0xFF111111);
    if (!_initialized) return const SizedBox.shrink();
    List<DeviceModel> devices = _devicesFromStorage.where((d) {
      final matchesSearch = searchQuery.isEmpty ||
        d.name.toLowerCase().contains(searchQuery.toLowerCase()) ||
        d.ip.toLowerCase().contains(searchQuery.toLowerCase()) ||
        d.type.toLowerCase().contains(searchQuery.toLowerCase());
      final typeMatch = typeFilter == 'all' || d.type == typeFilter;
      final statusMatch = filter == 'all' || d.status == filter;
      final favMatch = filter == 'favorites' ? favorites.contains(d.ip) : true;
      return matchesSearch && typeMatch && statusMatch && favMatch;
    }).toList();

    devices.sort((a, b) {
      int cmp;
      switch (sortBy) {
        case 'status':
          cmp = a.status.compareTo(b.status);
          break;
        case 'type':
          cmp = a.type.compareTo(b.type);
          break;
        case 'name':
        default:
          cmp = a.name.compareTo(b.name);
      }
      return isAscending ? cmp : -cmp;
    });

    // Analytics
    int total = _devicesFromStorage.length;
    int online = _devicesFromStorage.where((d) => d.status == 'online').length;
    int offline = _devicesFromStorage.where((d) => d.status == 'offline').length;
    // Simulate time-series for demo
    Map<String, List<double>> timeSeries = {};
    for (var device in _devicesFromStorage) {
      if (device.analytics != null && device.analytics.isNotEmpty) {
        String mainKey = device.analytics.keys.first;
        var mainValue = device.analytics[mainKey];
        if (mainValue is num) {
          timeSeries[device.ip] = List.generate(
            12,
            (i) => (mainValue as num).toDouble() + Random().nextDouble() * 2 - 1,
          );
        }
      }
    }

    // Collect all types for filter
    final allTypes = ['all', ...{for (var d in _devicesFromStorage) d.type}];

    // Collect all unique analytics keys from devices for dynamic columns
    final Set<String> allKeys = {};
    for (final device in devices) {
      allKeys.addAll(device.analytics.keys);
    }
    final List<String> sortedKeys = allKeys.toList()..sort();

    final List<Widget> pages = [
      // Home Page Content
      Stack(
        children: [
          Positioned.fill(
            child: RefreshIndicator(
              onRefresh: _refreshDevices,
              color: Colors.blueAccent,
              backgroundColor: baseColor,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32), // Reduced from 120 to 32
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 56, 20, 24), // Increased top and bottom padding
                    child: Card(
                      color: const Color(0xFF232323),
                      elevation: 6,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: const [
                            Text('IoT Dashboard',
                              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white),
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: 4),
                            Text('Monitor & Analyze your devices',
                              style: TextStyle(fontSize: 15, color: Colors.white54),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Selector bar for multi-select
                  if (isSelectionMode)
                  Padding(
                      padding: const EdgeInsets.only(top: 8, left: 20, right: 20),
                      child: Card(
                        color: Colors.blueAccent,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      children: [
                            IconButton(
                              icon: const Icon(Icons.close, color: Colors.white),
                              onPressed: () => setState(() => selectedCardIps.clear()),
                              tooltip: 'Cancel',
                            ),
                            Expanded(
                              child: Text(
                                '${selectedCardIps.length} selected',
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                              ),
                            ),
                        IconButton(
                              icon: const Icon(Icons.delete, color: Colors.white),
                              onPressed: selectedCardIps.isEmpty ? null : () async {
                                for (final ip in selectedCardIps) {
                                  await _deleteDeviceAndSave(ip);
                                }
                                setState(() => selectedCardIps.clear());
                              },
                              tooltip: 'Delete',
                            ),
                            IconButton(
                              icon: const Icon(Icons.compare_arrows, color: Colors.white),
                              onPressed: selectedCardIps.length < 2 ? null : () async {
                                setState(() {
                                  comparisonMode = true;
                                  selectedDevices = selectedCardIps.toList();
                                });
                                await _saveComparison();
                                setState(() => selectedCardIps.clear());
                              },
                              tooltip: 'Compare',
                                        ),
                                      ],
                                    ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Row(
                      children: [
                        Text('View:', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                        const SizedBox(width: 12),
                        IconButton(
                          icon: Icon(Icons.view_agenda, color: showCardLayout ? Colors.blueAccent : Colors.white38),
                          tooltip: 'Card View',
                          onPressed: () => setState(() => showCardLayout = true),
                        ),
                        IconButton(
                          icon: Icon(Icons.table_chart, color: !showCardLayout ? Colors.blueAccent : Colors.white38),
                          tooltip: 'Table View',
                          onPressed: () => setState(() => showCardLayout = false),
                        ),
                        const Spacer(),
                        SizedBox(
                          height: 36,
                          child: _isRefreshingAll
                              ? Center(
                                  child: SizedBox(
                                    width: 36,
                                    height: 36,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 3,
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.blueAccent),
                                    ),
                                  ),
                                )
                              : ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.blueAccent,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
                                  ),
                                  icon: const Icon(Icons.refresh, size: 20),
                                  label: const Text('Refresh All'),
                                  onPressed: () => _refreshAllDevices(showMessage: true),
                                ),
                        ),
                      ],
                    ),
                  ),
                  if (showCardLayout)
                  ...devices.map((device) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    child: GestureDetector(
                        onTap: () {
                          setState(() {
                            _isFirstClick = false;
                          });
                          if (isSelectionMode) {
                            setState(() {
                              if (selectedCardIps.contains(device.ip)) {
                                selectedCardIps.remove(device.ip);
                              } else {
                                selectedCardIps.add(device.ip);
                              }
                            });
                          } else {
                            _openAnalyticsPage(device);
                          }
                        },
                        onLongPress: () {
                          setState(() {
                            selectedCardIps.add(device.ip);
                          });
                        },
                      child: ClayContainer(
                          color: selectedCardIps.contains(device.ip)
                              ? Colors.blueAccent.withOpacity(0.18)
                              : baseColor,
                        spread: 2,
                        depth: 12,
                        borderRadius: 24,
                        child: Padding(
                          padding: const EdgeInsets.all(18.0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(iconForType(device.type), color: device.status == 'online' ? Colors.green : Colors.red, size: 32),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(device.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                                        const SizedBox(width: 8),
                                        if (favorites.contains(device.ip))
                                          const Icon(Icons.star, color: Colors.amber, size: 20),
                                        IconButton(
                                          icon: const Icon(Icons.refresh, color: Colors.blueAccent, size: 20),
                                          tooltip: 'Refresh from device',
                                          onPressed: () async {
                                            showScanSnackBar(
                                              'Refreshing device from IP...',
                                              backgroundColor: Colors.blueGrey,
                                              isLoading: true,
                                            );
                                            final updated = await _deviceService.fetchDeviceMerged(device.ip, onError: (err) {
                                              showScanSnackBar(
                                                'Refresh failed: $err',
                                                backgroundColor: Colors.red,
                                                isError: true,
                                              );
                                            });
                                            if (updated != null) {
                                              await _deviceService.updateDevice(updated);
                                              await _loadDevicesFromStorage();
                                              showScanSnackBar(
                                                'Device refreshed!',
                                                backgroundColor: Colors.green,
                                              );
                                            }
                                          },
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(device.ip, style: const TextStyle(color: Colors.white54, fontSize: 13)),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        if (device.analytics['temperature'] != null)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                            margin: const EdgeInsets.only(right: 12),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF6D4C1B), // brown/orange background
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(Icons.thermostat, color: Colors.orangeAccent, size: 18),
                                                const SizedBox(width: 4),
                                                Text(
                                                  '${device.analytics['temperature']}°C',
                                                  style: const TextStyle(color: Colors.orangeAccent, fontWeight: FontWeight.bold),
                                                ),
                                              ],
                                            ),
                                          ),
                                        if (device.analytics['humidity'] != null)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF1B3A6D), // blue background
                                              borderRadius: BorderRadius.circular(12),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(Icons.water_drop, color: Colors.lightBlueAccent, size: 18),
                                                const SizedBox(width: 4),
                                                Text(
                                                  '${device.analytics['humidity']}%',
                                                  style: const TextStyle(color: Colors.lightBlueAccent, fontWeight: FontWeight.bold),
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                    color: Colors.blueAccent.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(formatLastActive(device.lastActive), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )),
                  if (!showCardLayout)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                      child: Center(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minWidth: 140.0 + sortedKeys.length * 120.0),
                            child: DeviceDataGrid(devices: devices, sortedKeys: sortedKeys),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      Builder(
        builder: (context) => ScanPage(
          onDevicesChanged: () async {
            await _loadDevicesFromStorage();
          },
        ),
      ),
      const ProfilePage(),
    ];

    return Scaffold(
      backgroundColor: baseColor,
      body: Stack(
        children: [
          pages[_selectedIndex],
        ],
      ),
      floatingActionButton: (_selectedIndex == 0) ? Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.2),
                    blurRadius: 12,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
            child: FloatingActionButton(
              backgroundColor: Colors.blueAccent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              onPressed: () {
                String input = '';
                showDialog(
                  context: context,
                  builder: (context) => StatefulBuilder(
                    builder: (context, setState) => AlertDialog(
                      backgroundColor: const Color(0xFF181818),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide.none),
                      title: const Text('Add Device', style: TextStyle(color: Colors.white)),
                      content: TextField(
                        style: const TextStyle(color: Colors.white),
                        decoration: const InputDecoration(
                          labelText: 'IP Address or mDNS',
                          labelStyle: TextStyle(color: Colors.white70),
                          enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                          focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.blueAccent)),
                        ),
                        onChanged: (value) => setState(() => input = value),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
                        ),
                        TextButton(
                          onPressed: () async {
                            Navigator.pop(context);
                            if (input.isEmpty) return;
                            String? ipToAdd = input;
                            if (input.endsWith('.local')) {
                              // mDNS resolution is not implemented here, but you can add it if needed
                            }
                            final deviceService = DeviceService();
                            String errorMsg = 'Failed to fetch device info.';
                            final device = await deviceService.fetchDeviceMerged(ipToAdd, onError: (err) => errorMsg = err);
                            if (!mounted) return;
                            if (device != null) {
                                // Remove any device with the same name or IP before adding
                                await deviceService.deleteDevice(device.ip);
                                await deviceService.deleteDeviceByName(device.name);
                              final success = await deviceService.addDevice(device);
                              if (success) {
                                await _loadDevicesFromStorage();
                                showScanSnackBar(
                                  'Device ${device.name} added locally!',
                                  backgroundColor: Colors.green,
                                );
                              } else {
                                showScanSnackBar(
                                  'Failed to add device locally.',
                                  backgroundColor: Colors.red,
                                );
                              }
                            } else {
                              showScanSnackBar(
                                errorMsg,
                                backgroundColor: Colors.red,
                              );
                            }
                          },
                          child: const Text('Add', style: TextStyle(color: Colors.blueAccent)),
                        ),
                      ],
                    ),
                  ),
                );
              },
                child: const Icon(Icons.add_rounded, size: 32), // Modern icon
              ),
            ) : (_selectedIndex == 2) ? null : null, // Explicitly null for Profile page
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.only(bottom: 20), // Move nav bar up by 20px
        child: CustomBottomNavBar(
          onItemTapped: (index) async {
            if (index == 1) {
              setState(() => _selectedIndex = index);
              await Future.delayed(Duration(milliseconds: 100));
              if (mounted) await _loadDevicesFromStorage();
            } else {
              setState(() => _selectedIndex = index);
            }
            },
            selectedIndex: _selectedIndex,
          ),
      ),
    );
  }

  Widget _analyticsTile(String label, int value, Color color) {
    return Column(
      children: [
        Text('$value', style: TextStyle(color: color, fontSize: 22, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: Colors.white70)),
      ],
    );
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
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: Colors.transparent, width: 0)),
        ),
      ));
    });
    return Wrap(children: chips);
  }

  Future<void> _refreshDevices() async {
    await Future.delayed(const Duration(milliseconds: 800));
    setState(() {}); // In real app, fetch new data
  }

  void _showAddDeviceDialog() {
    String ip = '';
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: const Color(0xFF181818),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide.none),
          title: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
                tooltip: 'Back',
              ),
              const SizedBox(width: 8),
              const Text('Add Device', style: TextStyle(color: Colors.white)),
            ],
          ),
          content: TextField(
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              labelText: 'IP Address or mDNS',
              labelStyle: TextStyle(color: Colors.white70),
              enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
              focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.blueAccent)),
            ),
            onChanged: (value) => setState(() => ip = value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel', style: TextStyle(color: Colors.grey)),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                showScanSnackBar(
                  'Device added: $ip',
                  backgroundColor: Colors.green,
                );
              },
              child: const Text('Add', style: TextStyle(color: Colors.blueAccent)),
            ),
          ],
        ),
      ),
    );
  }

  void _openAnalyticsPage(DeviceModel device) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AnalyticsPage(device: device, allDevices: _devicesFromStorage),
      ),
    );
  }

  void _showComparisonBottomSheet(BuildContext context) async {
    final devices = _devicesFromStorage.where((d) => !deletedDevices.contains(d.ip)).toList();
    final result = await showModalBottomSheet<List<String>>(
      context: context,
      backgroundColor: const Color(0xFF181818),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return DeviceSelectionSheet(
          devices: devices,
          selectedDevices: selectedDevices,
        );
      },
    );

    if (result != null && mounted) {
      setState(() {
        selectedDevices = result;
      });
      await _deviceService.saveComparison(selectedDevices);
    }
  }

  Widget _buildAnalyticsPage() {
    if (!_initialized) return const SizedBox(height: 200);

    // Filter devices that have all required analytics keys
    final availableDevices = _devicesFromStorage.where((d) {
      if (d.analytics.isEmpty) return false;
      return d.analytics.keys.toSet().containsAll(selectedAnalyticsKeys.toSet());
    }).toList();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Chart type selection
          Padding(
            padding: const EdgeInsets.all(16),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF232323),
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
              children: [
                  for (final type in ['Line', 'Column'])
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => selectedGraph = type),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: selectedGraph == type ? Colors.blueAccent : Colors.transparent,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          alignment: Alignment.center,
                          child: Text(
                            type,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: selectedGraph == type ? Colors.white : Colors.white70,
                              fontSize: 15,
                            ),
                          ),
                        ),
                      ),
                ),
              ],
              ),
            ),
          ),
          // Analytics selection
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: _getAvailableAnalyticsKeys().map((key) {
                final isSelected = selectedAnalyticsKeys.contains(key);
                return FilterChip(
                  label: Text(key, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  selected: isSelected,
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        selectedAnalyticsKeys.add(key);
                      } else {
                        selectedAnalyticsKeys.remove(key);
                      }
                    });
                  },
                  selectedColor: Colors.blueAccent,
                  backgroundColor: const Color(0xFF232323),
                  labelStyle: TextStyle(color: isSelected ? Colors.white : Colors.white70),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                );
              }).toList(),
            ),
          ),
          // Chart
          if (selectedAnalyticsKeys.isNotEmpty && availableDevices.isNotEmpty)
            SizedBox(
              height: 300,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _buildAnalyticsChart(selectedGraph, selectedAnalyticsKeys, availableDevices.map((d) => d.ip).toList()),
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: Text(
                  'Select analytics metrics to view charts',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            ),
          // Download button
          const SizedBox(height: 16),
          Center(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.blueAccent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              icon: const Icon(Icons.download),
              label: const Text('Download'),
              onPressed: () {
                showModalBottomSheet(
                  context: context,
                  backgroundColor: const Color(0xFF181818),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  builder: (context) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Download as', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 16,
                          children: [
                            _downloadTypeButton('CSV', Icons.table_chart, onTap: () {/* TODO: implement CSV export */}),
                            _downloadTypeButton('Excel', Icons.grid_on, onTap: () {/* TODO: implement Excel export */}),
                            _downloadTypeButton('PNG', Icons.image, onTap: () {/* TODO: implement PNG export */}),
                            _downloadTypeButton('SVG', Icons.brush, onTap: () {/* TODO: implement SVG export */}),
                            _downloadTypeButton('PDF', Icons.picture_as_pdf, onTap: () {/* TODO: implement PDF export */}),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<String> _getAvailableAnalyticsKeys() {
    if (_devicesFromStorage.isEmpty) return [];
    final allKeys = _devicesFromStorage.first.analytics?.keys.toList() ?? [];
    return allKeys.where((key) => key is String).toList();
  }

  Widget _buildAnalyticsChart(String type, List<String> analyticsKeys, List<String> ips) {
    if (analyticsKeys.isEmpty) return SizedBox.shrink();
    
    // Get devices that have all required analytics keys
    final devices = _devicesFromStorage.where((d) {
      if (!ips.contains(d.ip)) return false;
      if (d.analytics.isEmpty) return false;
      // Convert keys to Set before using containsAll
      return d.analytics.keys.toSet().containsAll(analyticsKeys.toSet());
    }).toList();

    if (devices.isEmpty) {
      return const Center(
        child: Text(
          'No data available for selected metrics',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    final selectedKey = analyticsKeys.first;

    // Ensure every device has a 'pressure' value in analytics for the table
    for (final device in devices) {
      device.analytics['pressure'] ??= 1012.5;
    }

    if (type == 'Line') {
      // Debug print for devices and their history
      print('DEBUG: devices for line chart: \\${devices.length}');
      for (var d in devices) {
        print('Device: \\${d.name}, history: \\${d.history}');
      }
      // Build spots for the day filter using hour as x-axis
      final lineBarsData = devices.map((d) {
            final history = d.history;
        List<FlSpot> spots = [];
        if (_logFilter == 'day') {
          spots = history.where((entry) => entry.containsKey(selectedKey) && entry.containsKey('hour')).map((entry) {
            final hour = entry['hour'] ?? 0;
            final value = entry[selectedKey];
            return FlSpot((hour is num ? hour.toDouble() : 0), value is num ? value.toDouble() : 0);
          }).toList();
        } else {
          spots = history.asMap().entries.map((entry) {
              final i = entry.key;
              final day = entry.value;
              final v = day[selectedKey];
              return FlSpot(i.toDouble(), v is num ? v.toDouble() : 0);
            }).toList();
        }
        print('Device: \\${d.name}, spots: \\${spots}');
            return LineChartBarData(
              spots: spots,
              isCurved: true,
              color: Colors.blueAccent,
              barWidth: 2.5,
          dotData: FlDotData(show: false),
        );
      }).toList();
      // Fallback if all spots are empty
      if (lineBarsData.every((bar) => bar.spots.isEmpty)) {
        return const Center(child: Text('No data available for the selected day', style: TextStyle(color: Colors.white70)));
      }
      return LineChart(
        LineChartData(
          lineBarsData: lineBarsData,
          titlesData: FlTitlesData(
            show: true,
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 50,
                getTitlesWidget: (value, meta) => Text(value.toStringAsFixed(1), style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ),
              axisNameWidget: Text(selectedKey, style: const TextStyle(color: Colors.white70)),
              axisNameSize: 28,
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  // Only show label if value is a full hour (divisible by 60)
                  if (value % 60 == 0) {
                    final hour = value ~/ 60;
                    return Text(
                      '${hour.toString().padLeft(2, '0')}:00',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    );
                  }
                  return const SizedBox.shrink();
                },
              ),
              axisNameWidget: Text(
                _logFilter == 'day' ? 'Hour' : 'Index',
                style: const TextStyle(color: Colors.white70),
              ),
              axisNameSize: 28,
            ),
            rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          gridData: FlGridData(show: true, drawVerticalLine: false, getDrawingHorizontalLine: (value) => FlLine(color: Colors.white12, strokeWidth: 1)),
          borderData: FlBorderData(show: false),
        ),
      );
    } else if (type == 'Column') {
      return BarChart(
        BarChartData(
          barGroups: List.generate(devices.length, (i) {
            final d = devices[i];
            final history = d.history;
            final last = history.isNotEmpty ? history.last : {};
            final v = last[selectedKey] is num ? last[selectedKey].toDouble() : 0.0;
            return BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: v,
                  color: Colors.blueAccent,
                  width: 16,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
            );
          }),
          titlesData: FlTitlesData(
            show: true,
            leftTitles: AxisTitles(
              sideTitles: SideTitles(showTitles: true, reservedSize: 32),
              axisNameWidget: Text(selectedKey, style: const TextStyle(color: Colors.white70)),
              axisNameSize: 24,
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) => Text(value.toInt().toString(), style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ),
            ),
            rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: 1,
            getDrawingHorizontalLine: (value) => FlLine(color: Colors.white12, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
        ),
      );
    }
    return SizedBox.shrink();
  }

  Widget _buildAreaChart(List<Map<String, dynamic>> aggregated) {
    if (aggregated.isEmpty) {
      return const Center(child: Text('No data available', style: TextStyle(color: Colors.white70)));
    }

    List<LineChartBarData> lineBarsData = [];
    
    if (_logFilter == 'day') {
      // Check if temperature data exists
      if (aggregated.isNotEmpty && aggregated.first.containsKey('t')) {
        final tempSpots = aggregated.asMap().entries.map((entry) {
          final i = entry.key;
          final v = entry.value['t'];
          double x = double.tryParse(entry.value['ts'].toString().split(':').first) ?? i.toDouble();
          return FlSpot(x, v is num ? v.toDouble() : 0);
        }).toList();
        
        lineBarsData.add(LineChartBarData(
          spots: tempSpots,
          isCurved: true,
          color: Colors.redAccent,
          barWidth: 2.5,
          dotData: FlDotData(show: false),
          belowBarData: BarAreaData(
            show: true,
            color: Colors.redAccent.withOpacity(0.3),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.redAccent.withOpacity(0.4), Colors.redAccent.withOpacity(0.1)],
            ),
          ),
        ));
      }
      
      // Check if humidity data exists
      if (aggregated.isNotEmpty && aggregated.first.containsKey('h')) {
        final humiditySpots = aggregated.asMap().entries.map((entry) {
          final i = entry.key;
          final v = entry.value['h'];
          double x = double.tryParse(entry.value['ts'].toString().split(':').first) ?? i.toDouble();
          return FlSpot(x, v is num ? v.toDouble() : 0);
        }).toList();
        
        lineBarsData.add(LineChartBarData(
          spots: humiditySpots,
          isCurved: true,
          color: Colors.blueAccent,
          barWidth: 2.5,
          dotData: FlDotData(show: false),
          belowBarData: BarAreaData(
            show: true,
            color: Colors.blueAccent.withOpacity(0.3),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.blueAccent.withOpacity(0.4), Colors.blueAccent.withOpacity(0.1)],
            ),
          ),
        ));
      }
    } else {
      // For week/year, use the selected metric approach
      if (selectedMetrics.isNotEmpty) {
        for (int metricIndex = 0; metricIndex < selectedMetrics.length; metricIndex++) {
          final metric = selectedMetrics[metricIndex];
          Color color;
          switch (metric.toLowerCase()) {
            case 'h':
            case 'humidity':
              color = Colors.blueAccent;
              break;
            case 't':
            case 'temperature':
              color = Colors.redAccent;
              break;
            default:
              color = Colors.primaries[metricIndex % Colors.primaries.length];
          }
          
          final spots = aggregated.asMap().entries.map((entry) {
            final i = entry.key;
            final v = entry.value[metric];
            double x;
            if (_logFilter == 'day') {
              x = double.tryParse(entry.value['ts'].toString().split(':').first) ?? i.toDouble();
            } else {
              x = i.toDouble();
            }
            return FlSpot(x, v is num ? v.toDouble() : 0);
          }).toList();
          
          lineBarsData.add(LineChartBarData(
            spots: spots,
            isCurved: true,
            color: color,
            barWidth: 2.5,
            dotData: FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: color.withOpacity(0.3),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [color.withOpacity(0.4), color.withOpacity(0.1)],
              ),
            ),
          ));
        }
      }
    }

    return LineChart(
      LineChartData(
        lineBarsData: lineBarsData,
        backgroundColor: const Color(0xFF181818),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          horizontalInterval: 1,
          getDrawingHorizontalLine: (value) => FlLine(color: Colors.white.withOpacity(0.08), strokeWidth: 1),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border.all(color: Colors.white.withOpacity(0.1), width: 1),
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 50,
              interval: null,
              getTitlesWidget: (value, meta) {
                if (value == meta.min || value == meta.max || 
                    (value - meta.min) % ((meta.max - meta.min) / 4) < 0.1) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
            child: Text(
                      value.toStringAsFixed(1),
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
            );
                }
                return const SizedBox.shrink();
              },
            ),
            axisNameWidget: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _logFilter == 'day' ? 'Temperature (°C) / Humidity (%)' : selectedMetrics.length > 1 
                  ? 'Multiple Metrics' 
                  : _prettifyKey(selectedMetrics.first),
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ),
            axisNameSize: 30,
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              interval: _logFilter == 'day' ? 4 : null,
              getTitlesWidget: (value, meta) {
                if (_logFilter == 'day') {
                  // Show more detailed time labels
                  if (value == 0 || value == 6 || value == 12 || value == 18 || value == 23) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '${value.toInt()}:00',
                        style: const TextStyle(color: Colors.white54, fontSize: 12),
        ),
      );
    }
                  return const SizedBox.shrink();
                } else if (value == meta.min || value == meta.max || 
                          (value - meta.min) % ((meta.max - meta.min) / 3) < 0.1) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _logFilter == 'week' ? 'Day ${value.toInt() + 1}' : 'Month ${value.toInt() + 1}',
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
            axisNameWidget: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _logFilter == 'day' ? 'Hour of Day' : _logFilter == 'week' ? 'Day of Week' : 'Month of Year',
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ),
            axisNameSize: 30,
          ),
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        lineTouchData: LineTouchData(
          enabled: true,
          handleBuiltInTouches: true,
          touchTooltipData: LineTouchTooltipData(
            tooltipBgColor: Colors.black87,
            tooltipRoundedRadius: 8,
            tooltipPadding: const EdgeInsets.all(8),
            tooltipMargin: 8,
            getTooltipItems: (touchedSpots) {
              return touchedSpots.map((spot) {
                String label = '';
                if (_logFilter == 'day') {
                  if (spot.barIndex == 0 && aggregated.isNotEmpty && aggregated.first.containsKey('t')) {
                    label = 'Temperature: ${spot.y.toStringAsFixed(1)}°C';
                  } else if (spot.barIndex == 1 && aggregated.isNotEmpty && aggregated.first.containsKey('h')) {
                    label = 'Humidity: ${spot.y.toStringAsFixed(1)}%';
                  }
                } else if (selectedMetrics.isNotEmpty && spot.barIndex < selectedMetrics.length) {
                  final metric = selectedMetrics[spot.barIndex];
                  String unit = '';
                  switch (metric.toLowerCase()) {
                    case 'h':
                    case 'humidity':
                      unit = '%';
                      break;
                    case 't':
                    case 'temperature':
                      unit = '°C';
                      break;
                  }
                  label = '${_prettifyKey(metric)}: ${spot.y.toStringAsFixed(2)}$unit';
                }
                return LineTooltipItem(
                  label,
                  const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                );
              }).toList();
            },
          ),
          getTouchedSpotIndicator: (barData, spotIndexes) {
            return spotIndexes.map((index) {
              return TouchedSpotIndicatorData(
                FlLine(color: Colors.white70, strokeWidth: 2),
                FlDotData(
                  show: true,
                  getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
                    radius: 6,
                    color: Colors.white,
                    strokeWidth: 2,
                    strokeColor: barData.color ?? Colors.blueAccent,
                  ),
                ),
              );
            }).toList();
          },
          touchCallback: (event, response) {
            if (event is FlTapUpEvent || event is FlLongPressEnd || event is FlPanEndEvent) {
              setState(() {
                touchedIndex = null;
              });
            } else if (response != null && response.lineBarSpots != null && response.lineBarSpots!.isNotEmpty) {
              setState(() {
                touchedIndex = response.lineBarSpots!.first.x.toInt();
              });
            }
          },
        ),
      ),
    );
  }

  Widget _deviceInfoCard(DeviceModel device) {
    final statusColor = device.status == 'online' ? Colors.green : Colors.red;
    return Card(
      color: const Color(0xFF181818),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      margin: const EdgeInsets.only(bottom: 24),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(iconForType(device.type), color: statusColor, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(device.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.blueAccent.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(formatLastActive(device.lastActive), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.location_on, color: Colors.blueAccent, size: 18),
                const SizedBox(width: 4),
                Text(device.location ?? '-', style: const TextStyle(color: Colors.white70)),
                const Spacer(),
                Icon(Icons.wifi, color: Colors.blueAccent, size: 18),
                const SizedBox(width: 4),
                Text('${device.signalStrength} dBm', style: const TextStyle(color: Colors.white70)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.memory, color: Colors.blueAccent, size: 18),
                const SizedBox(width: 4),
                Text('FW: ${device.firmware}', style: const TextStyle(color: Colors.white70)),
                const Spacer(),
                Icon(Icons.access_time, color: Colors.blueAccent, size: 18),
                const SizedBox(width: 4),
                Text('Last: ${device.lastActive}', style: const TextStyle(color: Colors.white70)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.devices_other, color: Colors.blueAccent, size: 18),
                const SizedBox(width: 4),
                Text('Type: ${device.type}', style: const TextStyle(color: Colors.white70)),
                const Spacer(),
                Icon(Icons.code, color: Colors.blueAccent, size: 18),
                const SizedBox(width: 4),
                Text('MAC: ${device.mac}', style: const TextStyle(color: Colors.white70)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.lan, color: Colors.blueAccent, size: 18),
                const SizedBox(width: 4),
                Text('IP: ${device.ip}', style: const TextStyle(color: Colors.white70)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _openScanPageAndRefresh() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ScanPage(
          onDevicesChanged: () async {
            await _loadDevicesFromStorage();
          },
        ),
      ),
    );
    await _loadDevicesFromStorage();
  }

  Future<void> _refreshAllDevices({bool showMessage = true}) async {
    if (mounted && showMessage) {
      showScanSnackBar(
        'All devices have been refreshed!',
        backgroundColor: Colors.green,
      );
    }
    setState(() {
      _isRefreshingAll = true;
    });
    final List<DeviceModel> updatedDevices = [];
    for (final device in _devicesFromStorage) {
      final updated = await _deviceService.fetchDeviceMerged(device.ip);
      if (updated != null) {
        updatedDevices.add(updated);
      } else {
        updatedDevices.add(device); // fallback to old if fetch fails
      }
    }
    await _deviceService.saveDevices(updatedDevices);
    await _loadDevicesFromStorage();
    setState(() {
      _isRefreshingAll = false;
    });
  }

  // Helper for download type button
  Widget _downloadTypeButton(String label, IconData icon, {required VoidCallback onTap}) {
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF232323),
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      ),
      icon: Icon(icon, size: 20),
      label: Text(label),
      onPressed: onTap,
    );
  }

  Widget _modernTableHeader(String text, {double fontSize = 16, bool alignLeft = false, Color color = Colors.white}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 8),
      child: alignLeft
          ? Align(
              alignment: Alignment.centerLeft,
              child: Text(
                text,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: fontSize, color: color),
              ),
            )
          : Center(
              child: Text(
                text,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: fontSize, color: color),
              ),
            ),
    );
  }

  String _formatValueWithUnit(String key, dynamic value) {
    if (value == null) return '-';
    switch (key.toLowerCase()) {
      case 't':
      case 'temperature':
        return '$value°C';
      case 'h':
      case 'humidity':
        return '$value%';
      case 'pressure':
      case 'p':
        return '$value bar';
      case 'co2':
        return '$value ppm';
      default:
        return value.toString();
    }
  }

  void showDeviceAddedSuccessSnackBar(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white, size: 22),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Device successfully added',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: const EdgeInsets.only(left: 20, right: 20, bottom: 40),
        duration: const Duration(seconds: 3),
        elevation: 8,
      ),
    );
  }

  // Helper to show scan-style snackbars (copied from scan_page.dart)
  void showScanSnackBar(String message, {Color backgroundColor = Colors.blueAccent, bool isError = false, IconData? icon, bool isLoading = false, int navIndex = 1, int navItemCount = 3}) {
    CustomSnackbarOverlay.show(
      context,
      message: message,
        backgroundColor: backgroundColor,
      icon: isError ? Icons.warning_amber_rounded : (icon ?? Icons.check_circle),
      isLoading: isLoading,
      bottomOffset: 95.0, // Move snackbar 10px higher
    );
  }

  // Usage examples for all scan page toast variants:
  // showScanSnackBar('Device list refreshed!', backgroundColor: Colors.blueAccent, icon: Icons.sync);
  // showScanSnackBar('Device added successfully', backgroundColor: Colors.green);
  // showScanSnackBar('Failed to add device locally.', backgroundColor: Colors.red, isError: true);
  // showScanSnackBar('Location permission is required to scan the network.', backgroundColor: Colors.red, isError: true);
  // showScanSnackBar('Refreshing device from IP...', backgroundColor: Colors.blueGrey, icon: Icons.sync);
  // showScanSnackBar('Delete failed!', backgroundColor: Colors.red, isError: true);
  // showScanSnackBar('Device successfully removed', backgroundColor: Colors.green);

  Future<void> _requestWifiAccess() async {
    var status = await Permission.location.request();
    if (!await Permission.storage.isGranted) {
      await Permission.storage.request();
    }
    // For Android 11+ (API 30+), request manage external storage
    if (await Permission.storage.isGranted && await Permission.manageExternalStorage.isDenied) {
      await Permission.manageExternalStorage.request();
    }
    if (status.isGranted) {
      try {
        final info = NetworkInfo();
        final wifiName = await info.getWifiName();
        final wifiBSSID = await info.getWifiBSSID();
        // WiFi Info popup removed
      } catch (e) {
        print('Error getting WiFi info: $e');
      }
    } else {
      print('Location permission denied. Cannot access WiFi info.');
    }
  }

  String _prettifyKey(String key) {
    switch (key.toLowerCase()) {
      case 't':
      case 'temperature':
        return 'Temperature';
      case 'h':
      case 'humidity':
        return 'Humidity';
      case 'pressure':
        return 'Pressure';
      case 'light':
        return 'Light';
      case 'motion':
        return 'Motion';
      case 'sound':
        return 'Sound';
      default:
        return key.substring(0, 1).toUpperCase() + key.substring(1).toLowerCase();
    }
  }
}

class AnalyticsPage extends StatefulWidget {
  final DeviceModel device;
  final List<DeviceModel> allDevices;
  const AnalyticsPage({required this.device, required this.allDevices});

  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage> {
  String selectedGraph = 'Line';
  List<String> selectedIps = [];
  String _logFilter = 'day';
  List<Map<String, dynamic>> _logHistory = [];
  bool _isLoadingLog = false;
  List<String> selectedMetrics = [];
  int? touchedIndex; // Add missing variable
  final ScrollController _scrollController = ScrollController();
  final ScrollController _goBackScrollController = ScrollController();
  bool _isFirstClick = true; // Add this variable

  String _prettifyKey(String key) {
    switch (key.toLowerCase()) {
      case 't':
      case 'temperature':
        return 'Temperature';
      case 'h':
      case 'humidity':
        return 'Humidity';
      case 'pressure':
        return 'Pressure';
      case 'light':
        return 'Light';
      case 'motion':
        return 'Motion';
      case 'sound':
        return 'Sound';
      default:
        return key.substring(0, 1).toUpperCase() + key.substring(1).toLowerCase();
    }
  }

  List<Map<String, dynamic>> _aggregateLogData(List<Map<String, dynamic>> logHistory, String filter) {
    if (logHistory.isEmpty) return [];
    // Parse timestamps and sort
    List<Map<String, dynamic>> sorted = List.from(logHistory);
    sorted.sort((a, b) {
      DateTime da = DateTime.tryParse(a['ts'].toString()) ?? DateTime(1970);
      DateTime db = DateTime.tryParse(b['ts'].toString()) ?? DateTime(1970);
      return da.compareTo(db);
    });
    Map<String, Map<String, dynamic>> grouped = {};
    for (var entry in sorted) {
      DateTime dt = DateTime.tryParse(entry['ts'].toString()) ?? DateTime.now();
      String groupKey;
      switch (filter) {
        case 'day':
          groupKey = '${dt.hour}:${dt.minute.toString().padLeft(2, '0')}'; // minute-wise for more detail
          break;
        case 'week':
          groupKey = '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}'; // day-wise
          break;
        case 'year':
          groupKey = '${dt.year}-${dt.month.toString().padLeft(2, '0')}'; // month-wise
          break;
        default:
          groupKey = entry['ts'].toString();
      }
      if (!grouped.containsKey(groupKey)) {
        grouped[groupKey] = Map<String, dynamic>.from(entry);
        grouped[groupKey]!['ts'] = groupKey;
        grouped[groupKey]!['count'] = 1;
        grouped[groupKey]!['min'] = <String, num>{};
        grouped[groupKey]!['max'] = <String, num>{};
        // Initialize min/max for numeric fields
        for (var k in entry.keys) {
          if (k == 'ts') continue;
          var v = entry[k];
          if (v is num) {
            grouped[groupKey]!['min'][k] = v;
            grouped[groupKey]!['max'][k] = v;
          }
        }
      } else {
        // Track min/max for numeric fields (show actual values, not averages)
        for (var k in entry.keys) {
          if (k == 'ts') continue;
          var v = entry[k];
          if (v is num) {
            grouped[groupKey]!['min'][k] = (grouped[groupKey]!['min'][k] ?? v).compareTo(v) > 0 ? v : grouped[groupKey]!['min'][k];
            grouped[groupKey]!['max'][k] = (grouped[groupKey]!['max'][k] ?? v).compareTo(v) < 0 ? v : grouped[groupKey]!['max'][k];
            // Use the latest value instead of averaging
            grouped[groupKey]![k] = v;
          }
        }
        grouped[groupKey]!['count'] += 1;
      }
    }
    // Use actual values (latest) instead of averages
    List<Map<String, dynamic>> result = [];
    for (var g in grouped.values) {
      var newEntry = Map<String, dynamic>.from(g);
      // Keep the actual values as they are (no averaging)
      result.add(newEntry);
    }
    // Sort by timestamp again
    result.sort((a, b) {
      // For hour, parse as int; for day/month, parse as date
      if (filter == 'day') {
        List<String> ha = a['ts'].toString().split(':');
        List<String> hb = b['ts'].toString().split(':');
        int haInt = int.tryParse(ha[0]) ?? 0;
        int hbInt = int.tryParse(hb[0]) ?? 0;
        if (haInt != hbInt) return haInt.compareTo(hbInt);
        int maInt = int.tryParse(ha.length > 1 ? ha[1] : '0') ?? 0;
        int mbInt = int.tryParse(hb.length > 1 ? hb[1] : '0') ?? 0;
        return maInt.compareTo(mbInt);
      } else if (filter == 'week') {
        DateTime da = DateTime.tryParse(a['ts'].toString()) ?? DateTime(1970);
        DateTime db = DateTime.tryParse(b['ts'].toString()) ?? DateTime(1970);
        return da.compareTo(db);
      } else if (filter == 'year') {
        List<String> pa = a['ts'].toString().split('-');
        List<String> pb = b['ts'].toString().split('-');
        int ya = int.tryParse(pa[0]) ?? 0;
        int yb = int.tryParse(pb[0]) ?? 0;
        int ma = int.tryParse(pa.length > 1 ? pa[1] : '1') ?? 1;
        int mb = int.tryParse(pb.length > 1 ? pb[1] : '1') ?? 1;
        return ya != yb ? ya.compareTo(yb) : ma.compareTo(mb);
      }
      DateTime da = DateTime.tryParse(a['ts'].toString()) ?? DateTime(1970);
      DateTime db = DateTime.tryParse(b['ts'].toString()) ?? DateTime(1970);
      return da.compareTo(db);
    });
    // Don't limit points for better detail - let the chart handle it
    return result;
  }

  @override
  void initState() {
    super.initState();
    _logFilter = 'day';
    selectedGraph = 'Line';
    selectedIps = [widget.device.ip];
    _fetchLogData();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _goBackScrollController.dispose();
    super.dispose();
  }

  Future<void> _fetchLogData() async {
    setState(() { _isLoadingLog = true; });
    final ip = widget.device.ip;
    String endpoint = '/log/$_logFilter';
    try {
      final response = await http.get(Uri.parse('http://$ip$endpoint')).timeout(const Duration(seconds: 2));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        print('Fetched log data for $_logFilter:');
        print(data);
        if (data is List) {
          setState(() { _logHistory = List<Map<String, dynamic>>.from(data); });
        } else {
          setState(() { _logHistory = []; });
        }
      } else {
        setState(() { _logHistory = []; });
      }
    } catch (e) {
      print('Error fetching log data: $e');
      setState(() { _logHistory = []; });
    }
    setState(() { _isLoadingLog = false; });
    
    // Auto-select metrics based on filter type
    if (_logHistory.isNotEmpty) {
      final availableKeys = _logHistory.first.keys.where((k) => k != 'ts' && _logHistory.first[k] is num).toList();
      
      if (_logFilter == 'day') {
        // For day view, automatically select temperature and humidity if available
        List<String> dayMetrics = [];
        if (availableKeys.contains('t') || availableKeys.contains('temperature')) {
          dayMetrics.add(availableKeys.contains('t') ? 't' : 'temperature');
        }
        if (availableKeys.contains('h') || availableKeys.contains('humidity')) {
          dayMetrics.add(availableKeys.contains('h') ? 'h' : 'humidity');
        }
        // If no temp/humidity, select first available metric
        if (dayMetrics.isEmpty && availableKeys.isNotEmpty) {
          dayMetrics = [availableKeys.first];
        }
        setState(() { selectedMetrics = dayMetrics; });
      } else {
        // For week/year, select first available metric if none selected
        if (selectedMetrics.isEmpty && availableKeys.isNotEmpty) {
          setState(() { selectedMetrics = [availableKeys.first]; });
        }
      }
    }
  }

  Future<void> _refreshData() async {
    print('Refreshing data for filter: $_logFilter');
    await _fetchLogData();
  }

  void _debugDataFlow() {
    print('=== Debug Data Flow ===');
    print('Current filter: $_logFilter');
    print('Log history length: ${_logHistory.length}');
    if (_logHistory.isNotEmpty) {
      print('Available keys: ${_logHistory.first.keys.toList()}');
      print('Selected metrics: $selectedMetrics');
    }
    final aggregated = _aggregateLogData(_logHistory, _logFilter);
    print('Aggregated data length: ${aggregated.length}');
    if (aggregated.isNotEmpty) {
      print('Sample aggregated entry: ${aggregated.first}');
    }
    print('======================');
  }

  void _zoomIn() {
    // Implement zoom in functionality
    setState(() {
      // Zoom in logic will be implemented
    });
  }

  void _zoomOut() {
    // Implement zoom out functionality
    setState(() {
      // Zoom out logic will be implemented
    });
  }

  void _resetZoom() {
    // Implement reset zoom functionality
    setState(() {
      // Reset zoom logic will be implemented
    });
  }

  Future<void> _exportChartData() async {
    if (_logHistory.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No data to export')),
      );
      return;
    }

    try {
      final aggregated = _aggregateLogData(_logHistory, _logFilter);
      String csvData = 'Timestamp';
      
      // Add headers for all metrics
      for (final metric in selectedMetrics) {
        csvData += ',$metric';
      }
      csvData += '\n';
      
      // Add data rows
      for (final entry in aggregated) {
        csvData += '${entry['ts']}';
        for (final metric in selectedMetrics) {
          final value = entry[metric];
          csvData += ',${value?.toString() ?? ''}';
        }
        csvData += '\n';
      }
      
      // Share the CSV data
      await Share.share(
        csvData,
        subject: 'IoT Device Log Data - ${widget.device.name} - $_logFilter',
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error exporting data: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final double appBarHeight = kToolbarHeight + MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: const Color(0xFF181818),
      body: Stack(
        children: [
          // Main scrollable content
          SingleChildScrollView(
            controller: _goBackScrollController,
            child: Padding(
              padding: EdgeInsets.only(top: appBarHeight + 15, left: 16.0, right: 16.0, bottom: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Device Info Card
                  Card(
                    color: const Color(0xFF232323),
                    elevation: 4,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    margin: const EdgeInsets.only(bottom: 20),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(iconForType(widget.device.type), color: Colors.blueAccent, size: 32),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(widget.device.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.blueAccent.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(formatLastActive(widget.device.lastActive), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Icon(Icons.location_on, color: Colors.blueAccent, size: 18),
                              const SizedBox(width: 4),
                              Text(widget.device.location ?? '-', style: const TextStyle(color: Colors.white70)),
                              const Spacer(),
                              Icon(Icons.wifi, color: Colors.blueAccent, size: 18),
                              const SizedBox(width: 4),
                              Text('${widget.device.signalStrength} dBm', style: const TextStyle(color: Colors.white70)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(Icons.memory, color: Colors.blueAccent, size: 18),
                              const SizedBox(width: 4),
                              Text('FW: ${widget.device.firmware}', style: const TextStyle(color: Colors.white70)),
                              const Spacer(),
                              Icon(Icons.access_time, color: Colors.blueAccent, size: 18),
                              const SizedBox(width: 4),
                              Text('Last: ${widget.device.lastActive}', style: const TextStyle(color: Colors.white70)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(Icons.devices_other, color: Colors.blueAccent, size: 18),
                              const SizedBox(width: 4),
                              Text('Type: ${widget.device.type}', style: const TextStyle(color: Colors.white70)),
                              const Spacer(),
                              Icon(Icons.code, color: Colors.blueAccent, size: 18),
                              const SizedBox(width: 4),
                              Text('MAC: ${widget.device.mac}', style: const TextStyle(color: Colors.white70)),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(Icons.lan, color: Colors.blueAccent, size: 18),
                              const SizedBox(width: 4),
                              Text('IP: ${widget.device.ip}', style: const TextStyle(color: Colors.white70)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Filter Controls Card
                  Container(
                    color: const Color(0xFF181818),
                    padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 0),
                      child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                        const SizedBox(height: 10),
                        Center(
                          child: SizedBox(
                            width: 340,
                            child: CustomSegmentedControl(
                              segments: const ['Day', 'Week', 'Year'],
                              selectedIndexes: [
                                _logFilter == 'day' ? 0 : _logFilter == 'week' ? 1 : 2
                              ],
                              onSelectionChanged: (indexes) {
                                setState(() {
                                  _logFilter = indexes.first == 0 ? 'day' : indexes.first == 1 ? 'week' : 'year';
                                  selectedMetrics = [];
                                });
                                _fetchLogData();
                              },
                              multiSelect: false,
                              borderRadius: 16,
                              height: 48,
                            ),
                              ),
                          ),
                        const SizedBox(height: 10),
                          if (_logHistory.isNotEmpty)
                          Center(
                            child: SizedBox(
                              width: 340,
                              child: CustomSegmentedControl(
                                segments: _logHistory.first.keys.where((k) => k != 'ts' && _logHistory.first[k] is num).map((key) {
                                  if (key.toLowerCase() == 't' || key.toLowerCase() == 'temperature') return 'Temperature';
                                  if (key.toLowerCase() == 'h' || key.toLowerCase() == 'humidity') return 'Humidity';
                                  return key;
                                }).toList(),
                                selectedIndexes: List.generate(_logHistory.first.keys.where((k) => k != 'ts' && _logHistory.first[k] is num).length, (i) {
                                  final key = _logHistory.first.keys.where((k) => k != 'ts' && _logHistory.first[k] is num).elementAt(i);
                                  return selectedMetrics.contains(key) ? i : null;
                                }).whereType<int>().toList(),
                                onSelectionChanged: (indexes) {
                                    setState(() {
                                    final keys = _logHistory.first.keys.where((k) => k != 'ts' && _logHistory.first[k] is num).toList();
                                    selectedMetrics = indexes.map((i) => keys[i]).toList();
                                    });
                                  },
                                multiSelect: true,
                                borderRadius: 16,
                                height: 48,
                              ),
                            ),
                            )
                          else
                          Center(
                            child: SizedBox(
                              width: 340,
                              child: CustomSegmentedControl(
                                segments: const ['No metrics'],
                                selectedIndexes: const [],
                                onSelectionChanged: (_) {},
                                multiSelect: false,
                                borderRadius: 16,
                                height: 48,
                              ),
                            ),
                              ),
                        const SizedBox(height: 10),
                        Center(
                          child: SizedBox(
                            width: 340,
                            child: CustomSegmentedControl(
                              segments: const ['Line', 'Column'],
                              selectedIndexes: [
                                selectedGraph == 'Line' ? 0 : 1
                              ],
                              onSelectionChanged: (indexes) {
                                setState(() {
                                  selectedGraph = indexes.first == 0 ? 'Line' : 'Column';
                                });
                              },
                              multiSelect: false,
                              borderRadius: 16,
                              height: 48,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Export and additional controls
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            ElevatedButton.icon(
                              onPressed: _exportChartData,
                              icon: const Icon(Icons.download, size: 16),
                              label: const Text('Export Data'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.blueAccent,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              ),
                            ),
                            const SizedBox(width: 12),
                            ElevatedButton.icon(
                              onPressed: _refreshData,
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Refresh'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.greenAccent,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              ),
                            ),
                            const SizedBox(width: 12),
                            ElevatedButton.icon(
                              onPressed: _debugDataFlow,
                              icon: const Icon(Icons.bug_report, size: 16),
                              label: const Text('Debug'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.orangeAccent,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        // Zoom controls
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton(
                              onPressed: () => _zoomIn(),
                              icon: const Icon(Icons.zoom_in, color: Colors.white70),
                              tooltip: 'Zoom In',
                            ),
                            IconButton(
                              onPressed: () => _zoomOut(),
                              icon: const Icon(Icons.zoom_out, color: Colors.white70),
                              tooltip: 'Zoom Out',
                            ),
                            IconButton(
                              onPressed: () => _resetZoom(),
                              icon: const Icon(Icons.fullscreen_exit, color: Colors.white70),
                              tooltip: 'Reset Zoom',
                            ),
                          ],
                        ),
                            ],
                    ),
                  ),
                  // Legend
                  if (_logHistory.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: _logFilter == 'day' 
                          ? [
                              // Always show both temp and humidity for day view
                              if (_logHistory.isNotEmpty && _logHistory.first.containsKey('t'))
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                  child: Row(
                                    children: [
                                      Container(width: 16, height: 8, color: Colors.redAccent, margin: const EdgeInsets.only(right: 4)),
                                      const Text('Temperature', style: TextStyle(color: Colors.white70)),
                                    ],
                                  ),
                                ),
                              if (_logHistory.isNotEmpty && _logHistory.first.containsKey('h'))
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 8),
                                  child: Row(
                                    children: [
                                      Container(width: 16, height: 8, color: Colors.blueAccent, margin: const EdgeInsets.only(right: 4)),
                                      const Text('Humidity', style: TextStyle(color: Colors.white70)),
                                    ],
                                  ),
                                ),
                            ]
                          : selectedMetrics.map((metric) {
                          Color color;
                          switch (metric.toLowerCase()) {
                            case 'h':
                            case 'humidity':
                              color = Colors.blueAccent;
                              break;
                            case 't':
                            case 'temperature':
                              color = Colors.redAccent;
                              break;
                            default:
                              color = Colors.primaries[selectedMetrics.indexOf(metric) % Colors.primaries.length];
                          }
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(
                              children: [
                                Container(width: 16, height: 8, color: color, margin: const EdgeInsets.only(right: 4)),
                                Text(_prettifyKey(metric), style: const TextStyle(color: Colors.white70)),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  // Summary Statistics
                  if (_logHistory.isNotEmpty && selectedMetrics.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF232323),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.blueAccent.withOpacity(0.2)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Summary Statistics',
                            style: TextStyle(
                              color: Colors.blueAccent,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: selectedMetrics.map((metric) {
                              final values = _aggregateLogData(_logHistory, _logFilter).where((d) => d[metric] != null).map((d) => d[metric] as num).toList();
                              if (values.isEmpty) return const SizedBox.shrink();
                              
                              final min = values.reduce((a, b) => a < b ? a : b);
                              final max = values.reduce((a, b) => a > b ? a : b);
                              final avg = values.fold(0.0, (a, b) => a + b) / values.length;
                              
                              Color color;
                              IconData icon;
                              String unit = '';
                              
                              switch (metric.toLowerCase()) {
                                case 'h':
                                case 'humidity':
                                  color = Colors.blueAccent;
                                  icon = Icons.water_drop;
                                  unit = '%';
                                  break;
                                case 't':
                                case 'temperature':
                                  color = Colors.redAccent;
                                  icon = Icons.thermostat;
                                  unit = '°C';
                                  break;
                                default:
                                  color = Colors.primaries[selectedMetrics.indexOf(metric) % Colors.primaries.length];
                                  icon = Icons.analytics;
                              }
                              
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: color.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: color.withOpacity(0.3)),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(icon, color: color, size: 16),
                                        const SizedBox(width: 4),
                                        Text(
                                          _prettifyKey(metric),
                                          style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('Min', style: TextStyle(color: Colors.white70, fontSize: 10)),
                                              Text('${min.toStringAsFixed(1)}$unit', style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 14)),
                                            ],
                                          ),
                                        ),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('Avg', style: TextStyle(color: Colors.white70, fontSize: 10)),
                                              Text('${avg.toStringAsFixed(1)}$unit', style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 14)),
                                            ],
                                          ),
                                        ),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('Max', style: TextStyle(color: Colors.white70, fontSize: 10)),
                                              Text('${max.toStringAsFixed(1)}$unit', style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 14)),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  // Chart Card
                  Card(
                      color: const Color(0xFF23232A),
                      elevation: 8,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 24.0),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.start,
                              children: [
                                if (selectedMetrics.any((m) => m.toLowerCase().contains('temp')))
                                  Container(
                                    margin: const EdgeInsets.only(right: 16),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.redAccent.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(width: 10, height: 10, decoration: BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle)),
                                        const SizedBox(width: 6),
                                        const Text('Temperature (°C)', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 14)),
                                      ],
                                    ),
                                  ),
                                if (selectedMetrics.any((m) => m.toLowerCase().contains('hum')))
                                  Container(
                                    margin: const EdgeInsets.only(right: 16),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: Colors.blueAccent.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(width: 10, height: 10, decoration: BoxDecoration(color: Colors.blueAccent, shape: BoxShape.circle)),
                                        const SizedBox(width: 6),
                                        const Text('Humidity (%)', style: TextStyle(color: Colors.blueAccent, fontWeight: FontWeight.bold, fontSize: 14)),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Center(
                              child: SizedBox(
                                width: double.infinity,
                            height: 340,
                            child: _isLoadingLog
                                ? const Center(child: CircularProgressIndicator())
                                : _logHistory.isEmpty || selectedMetrics.isEmpty
                                    ? Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Text('No log data or metric selected', style: TextStyle(color: Colors.white70)),
                                          const SizedBox(height: 12),
                                          ElevatedButton.icon(
                                            onPressed: _fetchLogData,
                                            icon: const Icon(Icons.refresh),
                                            label: const Text('Retry'),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.blueAccent,
                                              foregroundColor: Colors.white,
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                            ),
                                          ),
                                        ],
                                      )
                                    : _buildLogAnalyticsChart(_logHistory),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Normal AppBar (when not scrolled)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Container(
                  height: appBarHeight,
                  color: Color(0xFF181818),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.arrow_back, color: Colors.white),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                      Expanded(
                        child: Text(
                          widget.device.name,
                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      SizedBox(width: 48),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildLogAnalyticsChart(List<Map<String, dynamic>> logHistory) {
    if (logHistory.isEmpty) {
      return const Center(child: Text('No data', style: TextStyle(color: Colors.white70)));
    }
    final chartData = logHistory;
    print('Chart data for _logFilter: ${chartData.length} points');
    // Use selectedGraph to determine chart type
    if (selectedGraph == 'Column') {
      // 1. Find all numeric keys (metrics) in the first entry
      final metrics = chartData.isNotEmpty
          ? chartData.first.keys.where((k) => k != 'ts' && chartData.first[k] is num).toList()
          : <String>[];
      // 2. Assign a color to each metric
      final colors = [Colors.redAccent, Colors.blueAccent, Colors.green, Colors.orange, Colors.purple, Colors.yellow];
      // 3. Build bar groups by time (x)
      List<BarChartGroupData> barGroups = [];
      for (int i = 0; i < chartData.length; i++) {
        final entry = chartData[i];
        List<BarChartRodData> rods = [];
        for (int m = 0; m < metrics.length; m++) {
          final key = metrics[m];
          final value = entry[key] is num ? (entry[key] as num).toDouble() : null;
          if (value != null) {
            rods.add(BarChartRodData(
              toY: value,
              color: colors[m % colors.length],
              width: 16, // wider bars
              borderRadius: BorderRadius.circular(4),
            ));
          }
        }
        if (rods.isNotEmpty) {
          barGroups.add(BarChartGroupData(x: i, barRods: rods, barsSpace: 4));
        }
      }
      // 4. X-axis labels: use hour, day, or index
      String getXAxisLabel(int i) {
        final entry = chartData[i];
        if (entry.containsKey('hour')) return '${entry['hour']}h';
        if (entry.containsKey('ts')) {
          final ts = entry['ts'].toString();
          if (ts.length <= 5) return ts; // e.g., '12:00'
          if (ts.length >= 10) return ts.substring(5, 10); // e.g., 'MM-DD'
          return ts;
        }
        return i.toString();
      }
      return Column(
        children: [
          Expanded(
            child: BarChart(
              BarChartData(
                barGroups: barGroups,
                groupsSpace: 24, // more space between groups
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    tooltipBgColor: Colors.black87,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final metric = metrics.length > rodIndex ? metrics[rodIndex] : '';
                      return BarTooltipItem(
                        '${metric.isNotEmpty ? metric : 'Value'}: ${rod.toY.toStringAsFixed(2)}',
                        TextStyle(color: rod.color ?? Colors.white, fontWeight: FontWeight.bold),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: true, reservedSize: 40),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (value, meta) {
                        int idx = value.toInt();
                        if (idx % 5 == 0 && idx < chartData.length) {
                          return Text(getXAxisLabel(idx), style: const TextStyle(color: Colors.white, fontSize: 10));
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  ),
                  rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                gridData: FlGridData(show: true, drawVerticalLine: false),
                borderData: FlBorderData(show: true, border: Border.all(color: Colors.grey.withOpacity(0.5))),
                minY: 0,
              ),
            ),
          ),
          // Legend
          Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: Wrap(
              spacing: 16,
              children: List.generate(metrics.length, (i) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 16, height: 8, color: colors[i % colors.length], margin: const EdgeInsets.only(right: 4)),
                  Text(metrics[i], style: const TextStyle(color: Colors.white70)),
                ],
              )),
            ),
          ),
        ],
      );
    }
    // Default: Line chart
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF232323),
        borderRadius: BorderRadius.circular(20),
      ),
      child: SizedBox(
        height: 220,
        width: double.infinity,
        child: LineChart(
          LineChartData(
            lineBarsData: [
              LineChartBarData(
                spots: chartData.asMap().entries.map((entry) {
                  return FlSpot(entry.key.toDouble(), entry.value['t'] is num ? (entry.value['t'] as num).toDouble() : 0);
                }).toList(),
                isCurved: false, // Jagged line
                color: Colors.red,
                barWidth: 2,
                dotData: FlDotData(show: false),
                belowBarData: BarAreaData(
                  show: true,
                  color: Colors.red.withOpacity(0.3),
                ),
              ),
              LineChartBarData(
                spots: chartData.asMap().entries.map((entry) {
                  return FlSpot(entry.key.toDouble(), entry.value['h'] is num ? (entry.value['h'] as num).toDouble() : 0);
                }).toList(),
                isCurved: false, // Jagged line
                color: Colors.blueAccent,
                barWidth: 2,
                dotData: FlDotData(show: false),
                belowBarData: BarAreaData(
                  show: true,
                  color: Colors.blueAccent.withOpacity(0.3),
                ),
              ),
            ],
            backgroundColor: Colors.transparent,
            minY: 0,
            maxY: 100,
            gridData: FlGridData(
              show: true,
              drawVerticalLine: false,
              getDrawingHorizontalLine: (value) => FlLine(
                color: Colors.grey.withOpacity(0.3),
                strokeWidth: 1,
              ),
            ),
            borderData: FlBorderData(
              show: true,
              border: Border.all(color: Colors.grey.withOpacity(0.5)),
            ),
            titlesData: FlTitlesData(
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 50,
                  getTitlesWidget: (value, meta) {
                    if (value == 0 || value == 20 || value == 40 || value == 60 || value == 80 || value == 100) {
                      return Text(
                        value.toStringAsFixed(0),
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 30,
                  getTitlesWidget: (value, meta) {
                    // Show data point index for actual JSON data
                    if (value.toInt() % 5 == 0 && value.toInt() < chartData.length) {
                      return Text(
                        '${value.toInt()}',
                        style: const TextStyle(color: Colors.white, fontSize: 10),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
              rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
              topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
            ),
            extraLinesData: ExtraLinesData(
              horizontalLines: [
                HorizontalLine(
                  y: 50,
                  color: Colors.grey,
                  strokeWidth: 1,
                  dashArray: [5, 5],
                  label: HorizontalLineLabel(
                    show: true,
                    style: const TextStyle(color: Colors.grey, fontSize: 10),
                    labelResolver: (line) => 'Previous: 50',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCard(String title, String value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
                ),
                Text(
                  value,
                  style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold),
              ),
              ],
          ),
        ),
      ],
      ),
    );
  }
}

class DeviceSelectionSheet extends StatefulWidget {
  final List<DeviceModel> devices;
  final List<String> selectedDevices;

  const DeviceSelectionSheet({
    super.key,
    required this.devices,
    required this.selectedDevices,
  });

  @override
  State<DeviceSelectionSheet> createState() => _DeviceSelectionSheetState();
}

class _DeviceSelectionSheetState extends State<DeviceSelectionSheet> {
  late List<String> selected;

  @override
  void initState() {
    super.initState();
    selected = List.from(widget.selectedDevices);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Select Devices',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, selected),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: Colors.white24),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: widget.devices.length,
            itemBuilder: (context, index) {
              final device = widget.devices[index];
              final isSelected = selected.contains(device.ip);
              return ListTile(
                title: Text(
                  device.name,
                  style: const TextStyle(color: Colors.white),
                ),
                subtitle: Text(
                  device.ip,
                  style: const TextStyle(color: Colors.white70),
                ),
                trailing: isSelected
                    ? const Icon(Icons.check_circle, color: Colors.blueAccent)
                    : const Icon(Icons.circle_outlined, color: Colors.white54),
                onTap: () {
                  setState(() {
                    if (isSelected) {
                      selected.remove(device.ip);
                    } else {
                      selected.add(device.ip);
                    }
                  });
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class DeviceDataSource extends DataGridSource {
  final List<DataGridRow> _rows;
  final BuildContext context;
  final List<DeviceModel> devices;
  final List<String> sortedKeys;

  DeviceDataSource(this.devices, this.sortedKeys, this.context)
      : _rows = devices.map((device) {
          return DataGridRow(cells: [
            DataGridCell<String>(columnName: 'Device Name', value: device.name),
            ...sortedKeys.map((key) => DataGridCell<String>(
                columnName: key,
                value: device.analytics[key]?.toString() ?? '-')),
            DataGridCell<Widget>(
              columnName: 'Actions',
              value: IconButton(
                icon: const Icon(Icons.code, color: Colors.blueAccent),
                tooltip: 'View JSON',
                onPressed: () {
                  showDialog(
                    context: context,
                    builder: (_) => AlertDialog(
                      backgroundColor: const Color(0xFF232323),
                      title: const Text('Device Analytics JSON', style: TextStyle(color: Colors.white)),
                      content: SingleChildScrollView(
                        child: Text(
                          const JsonEncoder.withIndent('  ').convert(device.analytics),
                          style: const TextStyle(color: Colors.white70, fontFamily: 'monospace'),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ]);
        }).toList();

  @override
  List<DataGridRow> get rows => _rows;

  @override
  DataGridRowAdapter buildRow(DataGridRow row) {
    final index = _rows.indexOf(row);
    return DataGridRowAdapter(
      color: index % 2 == 0
          ? AppTheme.clayHighlightColor
          : AppTheme.clayHighlightColor.withOpacity(0.85),
      cells: row.getCells().map<Widget>((cell) {
        if (cell.columnName == 'Actions' && cell.value is Widget) {
          return cell.value;
        }
        return Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 12.0),
          child: Text(
            cell.value.toString(),
            style: const TextStyle(color: Colors.white, fontSize: 15),
          ),
        );
      }).toList(),
    );
  }
}

class DeviceDataGrid extends StatelessWidget {
  final List<DeviceModel> devices;
  final List<String> sortedKeys;
  const DeviceDataGrid({super.key, required this.devices, required this.sortedKeys});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF232323),
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: SfDataGrid(
        source: DeviceDataSource(devices, sortedKeys, context),
        columns: [
          GridColumn(
            columnName: 'Device Name',
            label: Container(
              padding: const EdgeInsets.all(12.0),
              alignment: Alignment.center,
              color: Colors.blueGrey[900],
              child: const Text('Device Name', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 17, letterSpacing: 0.5)),
            ),
          ),
          ...sortedKeys.map((key) => GridColumn(
            columnName: key,
            label: Container(
              padding: const EdgeInsets.all(12.0),
              alignment: Alignment.center,
              color: Colors.blueGrey[900],
              child: Text(prettifyHeader(key), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 17, letterSpacing: 0.5)),
            ),
          )),
          GridColumn(
            columnName: 'Actions',
            label: Container(
              padding: const EdgeInsets.all(12.0),
              alignment: Alignment.center,
              color: Colors.blueGrey[900],
              child: const Text('Actions', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 17, letterSpacing: 0.5)),
            ),
          ),
        ],
        frozenColumnsCount: 1,
        gridLinesVisibility: GridLinesVisibility.both,
        headerGridLinesVisibility: GridLinesVisibility.both,
        columnWidthMode: ColumnWidthMode.auto,
        allowSorting: true,
        rowHeight: 52,
        headerRowHeight: 56,
      ),
    );
  }
}

String prettifyHeader(String key) {
  if (key.toLowerCase() == 'co2') return 'CO₂ (ppm)';
  if (key.toLowerCase() == 'humidity') return 'Humidity (%)';
  if (key.toLowerCase() == 'temperature') return 'Temperature (°C)';
  return key[0].toUpperCase() + key.substring(1).replaceAll('_', ' ');
}