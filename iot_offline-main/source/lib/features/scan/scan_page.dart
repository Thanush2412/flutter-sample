import 'package:flutter/material.dart';
import 'package:clay_containers/clay_containers.dart';
import 'dart:io';
import 'dart:async';
import '../../core/services/device_service.dart';
import '../../core/models/device_model.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:multicast_dns/multicast_dns.dart';
import 'dart:io' show Platform;
import 'package:network_info_plus/network_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../widgets/custom_bottom_nav_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../widgets/custom_snackbar_overlay.dart'; // Added import for CustomSnackbarOverlay

class CustomEndFloatWithOffset extends FloatingActionButtonLocation {
  final double bottomOffset;
  final double rightOffset;
  const CustomEndFloatWithOffset({this.bottomOffset = 36.0, this.rightOffset = 16.0});

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry scaffoldGeometry) {
    final double fabX = scaffoldGeometry.scaffoldSize.width
        - scaffoldGeometry.floatingActionButtonSize.width
        - rightOffset; // right margin
    final double fabY = scaffoldGeometry.scaffoldSize.height
        - scaffoldGeometry.floatingActionButtonSize.height
        - bottomOffset; // custom bottom margin
    return Offset(fabX, fabY);
  }
}

class ScanPage extends StatefulWidget {
  final Future<void> Function()? onDevicesChanged;
  const ScanPage({super.key, this.onDevicesChanged});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  List<Map<String, String>> _foundDevices = []; // {ip, name, live}
  List<Map<String, String>> _lastScanResults = []; // Store last scan results
  String _lastScanTime = ''; // Store timestamp of last scan
  bool _isScanning = false;
  String _status = '';
  int _currentScan = 0;
  int _totalScan = 255;
  bool _scanCancelled = false;
  List<DeviceModel> _devicesFromStorage = [];

  // Add scan mode state
  int _selectedScanMode = 0; // 0 = IP, 1 = Serial
  final List<String> _scanModes = ['IP', 'Serial'];
  // Fields for mDNS mode
  final TextEditingController _startRangeController = TextEditingController();
  final TextEditingController _endRangeController = TextEditingController();
  final TextEditingController _mdnsController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadDevicesFromStorage();
    _loadLastScanResults(); // Load saved scan results
  }

  Future<void> _loadDevicesFromStorage() async {
    final deviceService = DeviceService();
    final devices = await deviceService.loadDevices();
    if (mounted) {
      setState(() {
        _devicesFromStorage = devices;
      });
    }
  }

  // Save scan results to persistent storage
  Future<void> _saveLastScanResults() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Convert to proper JSON format for reliable storage
      final resultsJson = _lastScanResults.map((device) => jsonEncode(device)).toList();
      await prefs.setStringList('last_scan_results', resultsJson);
      await prefs.setString('last_scan_time', _lastScanTime);
      print('Saved ${_lastScanResults.length} scan results to storage at $_lastScanTime');
    } catch (e) {
      print('Error saving scan results: $e');
    }
  }

  // Load scan results from persistent storage
  Future<void> _loadLastScanResults() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final resultsJson = prefs.getStringList('last_scan_results') ?? [];
      final scanTime = prefs.getString('last_scan_time') ?? '';
      
      final results = resultsJson.map((json) {
        try {
          return Map<String, String>.from(jsonDecode(json));
        } catch (e) {
          print('Error parsing scan result: $e');
          return <String, String>{};
        }
      }).where((device) => device.isNotEmpty).toList();
      
      if (mounted) {
        setState(() {
          _lastScanResults = results;
          _lastScanTime = scanTime;
        });
        print('Loaded ${_lastScanResults.length} scan results from storage (scan time: $_lastScanTime)');
      }
    } catch (e) {
      print('Error loading scan results: $e');
    }
  }

  // Clear last scan results
  Future<void> _clearLastScanResults() async {
    setState(() {
      // Create a new empty list to force ListView rebuild
      _lastScanResults = [];
      _lastScanTime = '';
    });
    await _saveLastScanResults(); // Save empty state
    // Force a rebuild to ensure UI updates
    if (mounted) {
      setState(() {});
    }
    print('Cleared last scan results');
  }

  Future<void> _scanNetwork() async {
    // Directly request location permission (no popup)
    final status = await Permission.location.request();
    if (!status.isGranted) {
      if (mounted) {
        showScanSnackBar(
          'Location permission is required to scan the network.',
          backgroundColor: Colors.red,
        );
      }
      return;
    }
    setState(() {
      _foundDevices.clear();
      _isScanning = true;
      _status = 'Scanning...';
      _currentScan = 0;
      _scanCancelled = false;
    });

    final info = NetworkInfo();
    final ipStr = await info.getWifiIP();
    final maskStr = await info.getWifiSubmask();
    print('Local IP: $ipStr, Subnet Mask: $maskStr');
    if (ipStr != null && maskStr != null) {
      final ips = _getAllIpsInSubnet(ipStr, maskStr);
      print('Starting fast scan of ${ips.length} IPs...');
      print('First IP: ${ips.first}');
      print('Last IP: ${ips.last}');
      const int maxConcurrent = 100; // Increased for maximum speed
      _totalScan = ips.length;
      
      // Process IPs in larger batches for better performance
      for (int i = 0; i < ips.length; i += maxConcurrent) {
        if (_scanCancelled) break;
        
        final batch = ips.skip(i).take(maxConcurrent).toList();
        print('Processing batch ${(i ~/ maxConcurrent) + 1}: IPs ${i + 1} to ${i + batch.length}');
        
        // Use more aggressive parallel processing
        final futures = batch.map((ip) async {
          if (_scanCancelled) return;
          try {
            await _fastPingAndCheck(ip);
          } catch (e) {
            // Silently handle errors for speed
          }
          setState(() {
            _currentScan++;
            _totalScan = ips.length;
          });
        }).toList();
        
        await Future.wait(futures);
      }
      
      print('Fast scan completed. Found ${_foundDevices.length} devices.');
    } else {
      print('Failed to get network information');
      setState(() {
        _status = 'Failed to get network information.';
      });
    }
    
    setState(() {
      _isScanning = false;
      _lastScanResults = List.from(_foundDevices); // Store last scan results
      _lastScanTime = DateTime.now().toString(); // Set timestamp
      _status = _foundDevices.isEmpty ? 'No devices found.' : 'Scan complete.';
    });
    await _saveLastScanResults(); // Save to persistent storage
    if (widget.onDevicesChanged != null) {
      await widget.onDevicesChanged!();
      if (mounted) {
        showScanSnackBar(
          'Device list refreshed!',
          backgroundColor: Colors.blueAccent,
        );
      }
    }
  }

  Future<void> _scanMdnsRange() async {
    final startText = _startRangeController.text.trim();
    final endText = _endRangeController.text.trim();
    if (startText.isEmpty || endText.isEmpty) {
      showScanSnackBar(
        'Please enter both start and end values.',
        backgroundColor: Colors.red,
      );
      return;
    }
    // Extract prefix and numeric part
    final startMatch = RegExp(r'^(.*?)(\d+) ?$').firstMatch(startText);
    final endMatch = RegExp(r'^(.*?)(\d+) ?$').firstMatch(endText);
    if (startMatch == null || endMatch == null || startMatch.group(1) != endMatch.group(1)) {
      showScanSnackBar(
        'Start and End must have the same prefix and numeric part.',
        backgroundColor: Colors.red,
      );
      return;
    }
    final prefix = startMatch.group(1)!;
    final startNum = int.tryParse(startMatch.group(2)!);
    final endNum = int.tryParse(endMatch.group(2)!);
    if (startNum == null || endNum == null || startNum > endNum) {
      showScanSnackBar(
        'Invalid range.',
        backgroundColor: Colors.red,
      );
      return;
    }
    final padLength = startMatch.group(2)!.length;
    setState(() {
      _foundDevices.clear();
      _isScanning = true;
      _status = 'Fast scanning mDNS...';
      _currentScan = 0;
      _totalScan = endNum - startNum + 1;
    });
    
    final MDnsClient client = MDnsClient(rawDatagramSocketFactory: (dynamic host, int port, {bool? reuseAddress, bool? reusePort, int? ttl}) {
      return RawDatagramSocket.bind(host, port, reuseAddress: true, reusePort: false, ttl: ttl ?? 1);
    });
    await client.start();
    
    // Use parallel processing for mDNS scan
    final futures = <Future<void>>[];
    for (int i = startNum; i <= endNum; i++) {
      final hostname = '$prefix${i.toString().padLeft(padLength, '0')}.local';
      futures.add(_fastMdnsLookup(client, hostname));
    }
    
    await Future.wait(futures);
    client.stop();
    
    setState(() {
      _isScanning = false;
      _lastScanResults = List.from(_foundDevices);
      _lastScanTime = DateTime.now().toString();
      _status = _foundDevices.isEmpty ? 'No devices found.' : 'Fast mDNS scan complete.';
    });
    await _saveLastScanResults();
  }

  // Fast mDNS lookup method
  Future<void> _fastMdnsLookup(MDnsClient client, String hostname) async {
    try {
      await for (final IPAddressResourceRecord record in client.lookup<IPAddressResourceRecord>(
        ResourceRecordQuery.addressIPv4(hostname),
      ).timeout(const Duration(milliseconds: 300))) {
        setState(() {
          _foundDevices.add({
            'ip': record.address.address,
            'name': hostname,
            'mdns': hostname,
            'live': '',
            'data': '',
            'reachable': 'yes',
          });
        });
      }
    } catch (_) {
      // Timeout or not found - skip silently
    }
    
    setState(() {
      _currentScan++;
    });
  }

  // Helper for background scan (can be called from background service) - only /live endpoints
  static Future<List<Map<String, String>>> fastBackgroundScan() async {
    final info = NetworkInfo();
    final ipStr = await info.getWifiIP();
    final maskStr = await info.getWifiSubmask();
    List<Map<String, String>> found = [];
    if (ipStr != null && maskStr != null) {
      final ips = _getAllIpsInSubnetStatic(ipStr, maskStr);
      const int maxConcurrent = 20;
      for (int i = 0; i < ips.length; i += maxConcurrent) {
        final batch = ips.skip(i).take(maxConcurrent).toList();
        final results = await Future.wait(batch.map((ip) async {
          try {
            // Only check for /live endpoint
            try {
              final response = await http.get(Uri.parse('http://$ip/live')).timeout(const Duration(milliseconds: 1000));
              if (response.statusCode == 200) {
                return {
                  'ip': ip,
                  'name': '',
                  'live': 'live',
                  'data': '',
                  'reachable': 'yes',
                };
              }
            } catch (_) {}
          } catch (_) {}
          return null;
        }));
        found.addAll(results.whereType<Map<String, String>>());
      }
    }
    return found;
  }

  Future<String> _getLocalSubnet() async {
    try {
      final info = NetworkInfo();
      final ip = await info.getWifiIP();
      if (ip != null && ip.contains('.')) {
        final parts = ip.split('.');
        return '${parts[0]}.${parts[1]}.${parts[2]}';
      }
    } catch (e) {
      print('Error getting local subnet: $e');
    }
    return '';
  }

  Future<void> _pingAndCheckEndpoints(String ip) async {
    try {
      print('Checking $ip/live...');
      final response = await http.get(Uri.parse('http://$ip/live')).timeout(const Duration(milliseconds: 800));
      print('Response from $ip/live: ${response.statusCode}');
      if (response.statusCode == 200) {
        try {
          final data = jsonDecode(response.body);
          if (data is Map<String, dynamic>) {
            print('Found device at $ip with valid JSON response');
            
            // Try to get mDNS name for this IP
            String mdnsName = '';
            try {
              final MDnsClient client = MDnsClient(rawDatagramSocketFactory: (dynamic host, int port, {bool? reuseAddress, bool? reusePort, int? ttl}) {
                return RawDatagramSocket.bind(host, port, reuseAddress: true, reusePort: false, ttl: ttl ?? 1);
              });
              await client.start();
              
              // Try common mDNS suffixes
              final suffixes = ['.local', '.home', '.lan'];
              for (final suffix in suffixes) {
                try {
                  await for (final record in client.lookup<IPAddressResourceRecord>(ResourceRecordQuery.addressIPv4('$ip$suffix'))) {
                    if (record.address.address == ip) {
                      mdnsName = '$ip$suffix';
                      break;
                    }
                  }
                } catch (_) {}
              }
              client.stop();
            } catch (e) {
              print('mDNS lookup failed for $ip: $e');
            }
            
            setState(() {
              _foundDevices.add({
                'ip': ip,
                'name': data['name'] ?? '',
                'mdns': mdnsName,
                'endpoint': '/live',
                'reachable': 'yes',
              });
            });
          } else {
            print('Invalid JSON structure from $ip/live');
          }
        } catch (e) {
          print('Invalid JSON from $ip/live: $e');
        }
      } else {
        print('HTTP ${response.statusCode} from $ip/live');
      }
    } catch (e) {
      print('Error for $ip/live: $e');
    }
  }

  void _cancelScan() {
    setState(() {
      _scanCancelled = true;
      _isScanning = false;
      _status = 'Scan cancelled.';
    });
  }

  // Helper to show scan-style snackbars (same as home page)
  void showScanSnackBar(String message, {Color backgroundColor = Colors.blueAccent, bool isError = false, IconData? icon, bool isLoading = false}) {
    CustomSnackbarOverlay.show(
      context,
      message: message,
      backgroundColor: backgroundColor,
      icon: isError ? Icons.warning_amber_rounded : (icon ?? Icons.check_circle),
      isLoading: isLoading,
      bottomOffset: 95.0, // Move snackbar higher
    );
  }

    // Fast scanning method for maximum speed - only /live endpoints
  Future<void> _fastPingAndCheck(String ip) async {
    try {
      // Only check for /live endpoint - skip ping check for speed
      final response = await http.get(
        Uri.parse('http://$ip/live'),
        headers: {'Connection': 'close'}, // Close connection immediately
      ).timeout(const Duration(milliseconds: 500)); // Reduced timeout for speed
      
      if (response.statusCode == 200) {
        try {
          final data = jsonDecode(response.body);
          if (data is Map<String, dynamic>) {
            // Skip mDNS lookup for speed - just store the device
            print('Found device with /live endpoint: $ip');
            setState(() {
              _foundDevices.add({
                'ip': ip,
                'name': data['name'] ?? '',
                'mdns': '', // Skip mDNS for speed
                'endpoint': '/live',
                'reachable': 'yes',
              });
            });
          }
        } catch (e) {
          // Invalid JSON - skip silently for speed
        }
      }
    } catch (e) {
      // Silently handle all errors for maximum speed
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color baseColor = const Color(0xFF111111);
    final parentContext = context;
    return Scaffold(
      backgroundColor: baseColor,
      appBar: AppBar(
        backgroundColor: baseColor,
        title: const Text('Scan Devices', style: TextStyle(color: Colors.white)),
        centerTitle: true,
        elevation: 0,
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Custom segmented button styled like the screenshot with animated sliding pill
                Padding(
                  padding: const EdgeInsets.only(bottom: 16.0, left: 48.0, right: 48.0),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final segmentCount = _scanModes.length;
                      final segmentWidth = (constraints.maxWidth - 8) / segmentCount; // 8 for total margin
                      return Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFF232326), // dark gray background
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Stack(
                          children: [
                            // Animated sliding pill
                            AnimatedAlign(
                              alignment: _selectedScanMode == 0
                                  ? Alignment.centerLeft
                                  : Alignment.centerRight,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.ease,
                              child: Container(
                                width: segmentWidth,
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                                height: 36,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2196F3), // blue pill
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                            Row(
                              children: List.generate(_scanModes.length, (i) {
                                final bool selected = i == _selectedScanMode;
                                return Expanded(
                                  child: GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        _selectedScanMode = i;
                                      });
                                    },
                                    child: Container(
                                      alignment: Alignment.center,
                                      height: 44,
                                      child: Text(
                                        _scanModes[i],
                                        style: TextStyle(
                                          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                                          color: selected ? Colors.white : const Color(0xFF6E6E73),
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                if (_selectedScanMode == 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                    child: Card(
                      color: const Color(0xFF232326),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18.0, vertical: 24.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            alwaysVisibleSuffixField(
                              controller: _startRangeController,
                              label: 'Start',
                              keyboardType: TextInputType.text,
                            ),
                            const SizedBox(height: 8),
                            const Center(
                              child: Text(
                                'to',
                                style: TextStyle(color: Colors.white54, fontSize: 16),
                              ),
                            ),
                            const SizedBox(height: 8),
                            alwaysVisibleSuffixField(
                              controller: _endRangeController,
                              label: 'End',
                              keyboardType: TextInputType.text,
                            ),
                            const SizedBox(height: 24),
                            SizedBox(
                              height: 54,
                              width: double.infinity,
                              child: ElevatedButton(
                                onPressed: _isScanning ? null : _scanMdnsRange,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2196F3),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  elevation: 0,
                                ),
                                child: Text(
                                  _isScanning ? 'Scanning...' : 'Start Scan',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 22,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (_selectedScanMode == 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 0),
                    child: SizedBox(
                      height: 54,
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isScanning ? null : _scanNetwork,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2196F3),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          _isScanning ? 'Scanning...' : 'Start Scan',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 22,
                          ),
                        ),
                    ),
                  ),
                ),
                if (_isScanning) ...[
                  const SizedBox(height: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color(0xFF181818),
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.2),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.radar, color: Colors.blueAccent, size: 20),
                              const SizedBox(width: 8),
                              const Text(
                                'Fast Scanning Network',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '$_currentScan / $_totalScan',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Theme(
                            data: Theme.of(context).copyWith(
                              progressIndicatorTheme: const ProgressIndicatorThemeData(
                                color: Colors.blueAccent,
                                linearTrackColor: Color(0xFF222222),
                              ),
                            ),
                            child: LinearProgressIndicator(
                              value: _currentScan / _totalScan,
                              backgroundColor: const Color(0xFF222222),
                              minHeight: 8,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                '${((_currentScan / _totalScan) * 100).toStringAsFixed(1)}% Complete',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _cancelScan,
                                icon: const Icon(Icons.cancel, color: Colors.redAccent, size: 16),
                                label: const Text('Cancel', style: TextStyle(color: Colors.redAccent, fontSize: 12)),
                                style: TextButton.styleFrom(
                                  backgroundColor: Colors.transparent,
                                  foregroundColor: Colors.redAccent,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Text(_status, style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(bottom: 120),
                  child: _buildDeviceList(),
                ),
              ],
            ),
          ),
        ],
      ),
      // floatingActionButton removed
      // floatingActionButtonLocation removed
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadDevicesFromStorage();
    _loadLastScanResults(); // Reload scan results when page becomes active
  }

  // Utility: get all host IPs in a subnet, scanning the entire range
  List<String> _getAllIpsInSubnet(String ip, String mask) {
    int ipInt = _ipToInt(ip);
    int maskInt = _ipToInt(mask);
    int network = ipInt & maskInt;
    int broadcast = network | (~maskInt & 0xFFFFFFFF);
    List<String> ips = [];
    
    // Scan all IPs in the subnet (including current device)
    // Start from network + 1 (first usable IP) to broadcast - 1 (last usable IP)
    for (int i = network + 1; i < broadcast; i++) {
      ips.add(_intToIp(i));
    }
    
    print('Local IP: $ip');
    print('Subnet Mask: $mask');
    print('Network Address: ${_intToIp(network)}');
    print('Broadcast Address: ${_intToIp(broadcast)}');
    print('Scanning subnet: ${_intToIp(network + 1)} to ${_intToIp(broadcast - 1)}');
    print('Total IPs to scan: ${ips.length}');
    
    return ips;
  }

  int _ipToInt(String ip) {
    final parts = ip.split('.').map(int.parse).toList();
    return (parts[0] << 24) | (parts[1] << 16) | (parts[2] << 8) | parts[3];
  }

  String _intToIp(int n) {
    return '${(n >> 24) & 0xFF}.${(n >> 16) & 0xFF}.${(n >> 8) & 0xFF}.${n & 0xFF}';
  }

  // Static version of _getAllIpsInSubnet for background use
  static List<String> _getAllIpsInSubnetStatic(String ip, String mask) {
    int ipInt = _ipToIntStatic(ip);
    int maskInt = _ipToIntStatic(mask);
    int network = ipInt & maskInt;
    int broadcast = network | (~maskInt & 0xFFFFFFFF);
    List<String> ips = [];
    
    // Scan all IPs in the subnet (including current device)
    // Start from network + 1 (first usable IP) to broadcast - 1 (last usable IP)
    for (int i = network + 1; i < broadcast; i++) {
      ips.add(_intToIpStatic(i));
    }
    
    return ips;
  }
  static int _ipToIntStatic(String ip) {
    final parts = ip.split('.').map(int.parse).toList();
    return (parts[0] << 24) | (parts[1] << 16) | (parts[2] << 8) | parts[3];
  }
  static String _intToIpStatic(int ip) {
    return '${(ip >> 24) & 0xFF}.${(ip >> 16) & 0xFF}.${(ip >> 8) & 0xFF}.${ip & 0xFF}';
  }

  // Format scan time for display
  String _formatScanTime(String timestamp) {
    try {
      final dateTime = DateTime.parse(timestamp);
      final now = DateTime.now();
      final difference = now.difference(dateTime);
      
      if (difference.inMinutes < 1) {
        return 'Just now';
      } else if (difference.inMinutes < 60) {
        return '${difference.inMinutes}m ago';
      } else if (difference.inHours < 24) {
        return '${difference.inHours}h ago';
      } else {
        return '${difference.inDays}d ago';
      }
    } catch (e) {
      return 'Unknown time';
    }
  }

  Widget _buildDeviceList() {
    if (_lastScanResults.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Last Scan Results', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(width: 8),
              if (_lastScanTime.isNotEmpty)
                Text(
                  '(${_formatScanTime(_lastScanTime)})',
                  style: const TextStyle(color: Colors.white54, fontSize: 14),
                ),
              const Spacer(),
              IconButton(
                onPressed: _clearLastScanResults,
                icon: const Icon(Icons.delete, color: Colors.redAccent, size: 20),
                tooltip: 'Clear last scan results',
              ),
            ],
          ),
          const SizedBox(height: 16),
          ListView.builder(
            key: ValueKey('${_lastScanResults.length}_${_lastScanResults.map((d) => d['ip']).join('_')}'), // Force rebuild when list changes
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _lastScanResults.length,
            itemBuilder: (context, index) {
              final device = _lastScanResults[index];
              final ip = device['ip'] ?? '';
              final name = device['name'] ?? '';
              final mdns = device['mdns'] ?? '';
              final endpoint = device['endpoint'] ?? '';
              final reachable = device['reachable'] ?? 'no';
              final alreadyAdded = _devicesFromStorage.any((d) => d.ip == ip);
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Card(
                  color: const Color(0xFF181818),
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.history, color: Colors.white38, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (name.isNotEmpty)
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  Text(
                                    ip,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 14,
                                    ),
                                  ),
                                  if (mdns.isNotEmpty)
                                    Text(
                                      mdns,
                                      style: const TextStyle(
                                        color: Colors.blueAccent,
                                        fontSize: 12,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (endpoint.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.lightGreen.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  endpoint,
                                  style: const TextStyle(
                                    color: Colors.lightGreen,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (alreadyAdded)
                              const Icon(Icons.check_circle, color: Colors.green, size: 24)
                            else
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: _isScanning ? null : () async {
                                      final deviceService = DeviceService();
                                      String errorMsg = 'Failed to fetch device info.';
                                      final device = await deviceService.fetchDeviceMerged(ip, onError: (err) => errorMsg = err);
                                      if (!mounted) return;
                                      if (device != null) {
                                        final success = await deviceService.addDevice(device);
                                        if (success) {
                                          if (widget.onDevicesChanged != null) {
                                            await widget.onDevicesChanged!();
                                          }
                                          await _loadDevicesFromStorage();
                                          if (!mounted) return;
                                          showScanSnackBar(
                                            'Device ${device.name} added successfully',
                                            backgroundColor: Colors.green,
                                          );
                                        } else {
                                          if (!mounted) return;
                                          showScanSnackBar(
                                            'Failed to add device locally.',
                                            backgroundColor: Colors.red,
                                          );
                                        }
                                      } else {
                                        if (!mounted) return;
                                        showScanSnackBar(
                                          errorMsg,
                                          backgroundColor: Colors.red,
                                        );
                                      }
                                    },
                                    icon: const Icon(Icons.add, color: Colors.blueAccent, size: 20),
                                    tooltip: 'Add device',
                                  ),
                                  IconButton(
                                    onPressed: () {
                                      print('Deleting item at index $index, current count: ${_lastScanResults.length}');
                                      setState(() {
                                        // Create a new list instance to force ListView rebuild
                                        _lastScanResults = List.from(_lastScanResults)..removeAt(index);
                                      });
                                      print('After deletion, count: ${_lastScanResults.length}');
                                      // Save in background without blocking UI
                                      _saveLastScanResults();
                                    },
                                    icon: const Icon(Icons.remove_circle, color: Colors.redAccent, size: 20),
                                    tooltip: 'Remove from last scan',
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      );
    } else if (_foundDevices.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Current Scan Results', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          ListView.builder(
            key: ValueKey('${_foundDevices.length}_${_foundDevices.map((d) => d['ip']).join('_')}'), // Force rebuild when list changes
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _foundDevices.length,
            itemBuilder: (context, index) {
              final device = _foundDevices[index];
              final ip = device['ip'] ?? '';
              final name = device['name'] ?? '';
              final mdns = device['mdns'] ?? '';
              final endpoint = device['endpoint'] ?? '';
              final reachable = device['reachable'] ?? 'no';
              final alreadyAdded = _devicesFromStorage.any((d) => d.ip == ip);
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Card(
                  color: const Color(0xFF181818),
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.wifi, color: reachable == 'yes' ? Colors.green : Colors.grey, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (name.isNotEmpty)
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  Text(
                                    ip,
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 14,
                                    ),
                                  ),
                                  if (mdns.isNotEmpty)
                                    Text(
                                      mdns,
                                      style: const TextStyle(
                                        color: Colors.blueAccent,
                                        fontSize: 12,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (endpoint.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.lightGreen.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  endpoint,
                                  style: const TextStyle(
                                    color: Colors.lightGreen,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (alreadyAdded)
                              const Icon(Icons.check_circle, color: Colors.green, size: 24)
                            else
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: _isScanning ? null : () async {
                                      final deviceService = DeviceService();
                                      String errorMsg = 'Failed to fetch device info.';
                                      final device = await deviceService.fetchDeviceMerged(ip, onError: (err) => errorMsg = err);
                                      if (!mounted) return;
                                      if (device != null) {
                                        final success = await deviceService.addDevice(device);
                                        if (success) {
                                          if (widget.onDevicesChanged != null) {
                                            await widget.onDevicesChanged!();
                                          }
                                          await _loadDevicesFromStorage();
                                          if (!mounted) return;
                                          showScanSnackBar(
                                            'Device ${device.name} added successfully',
                                            backgroundColor: Colors.green,
                                          );
                                        } else {
                                          if (!mounted) return;
                                          showScanSnackBar(
                                            'Failed to add device locally.',
                                            backgroundColor: Colors.red,
                                          );
                                        }
                                      } else {
                                        if (!mounted) return;
                                        showScanSnackBar(
                                          errorMsg,
                                          backgroundColor: Colors.red,
                                        );
                                      }
                                    },
                                    icon: const Icon(Icons.add, color: Colors.blueAccent, size: 20),
                                    tooltip: 'Add device',
                                  ),
                                  IconButton(
                                    onPressed: () {
                                      setState(() {
                                        // Create a new list instance to force ListView rebuild
                                        _foundDevices = List.from(_foundDevices)..removeAt(index);
                                      });
                                    },
                                    icon: const Icon(Icons.remove_circle, color: Colors.redAccent, size: 20),
                                    tooltip: 'Remove from current scan',
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      );
    } else {
      return Center(child: Text(_isScanning ? 'Scanning...' : 'No devices found.', style: const TextStyle(color: Colors.white70)));
    }
  }
}

// Helper widget for always-visible suffix
Widget alwaysVisibleSuffixField({
  required TextEditingController controller,
  required String label,
  TextInputType? keyboardType,
}) {
  return Stack(
    alignment: Alignment.centerRight,
    children: [
      TextField(
        controller: controller,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white70),
          filled: true,
          fillColor: Colors.transparent,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF444444)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF444444)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF2196F3), width: 2),
          ),
          contentPadding: const EdgeInsets.only(left: 16, right: 60, top: 20, bottom: 20),
        ),
        style: const TextStyle(color: Colors.white, fontSize: 18),
      ),
      // Padding(
      //   padding: const EdgeInsets.only(right: 18),
      //   child: Text('.local', style: TextStyle(color: Colors.white38, fontSize: 16)),
      // ),
    ],
  );
} 