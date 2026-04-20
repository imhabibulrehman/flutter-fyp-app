// ManagerDashboardScreen.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:vehicle_tracking_app/core/constants/app_theme.dart';
import 'package:vehicle_tracking_app/features/tracking/screens/route_history_screen.dart';
import 'package:vehicle_tracking_app/features/tracking/screens/alert_history_screen.dart';
import 'package:vehicle_tracking_app/features/tracking/screens/optimize_route_screen.dart';

class ManagerDashboardScreen extends StatefulWidget {
  const ManagerDashboardScreen({super.key});

  @override
  State<ManagerDashboardScreen> createState() => _ManagerDashboardScreenState();
}

class _ManagerDashboardScreenState extends State<ManagerDashboardScreen> {
  final _auth = FirebaseAuth.instance;
  late DatabaseReference _database;
  bool _loading = true;
  List<Map<String, dynamic>> _vehicles = [];
  File? _lastGeneratedPdf;

  @override
  void initState() {
    super.initState();

    _database = FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL:
      'https://vehicletrackingapp-1ee05-default-rtdb.asia-southeast1.firebasedatabase.app',
    ).ref();

    _fetchFleetData();
  }

  Future<void> _fetchFleetData() async {
    setState(() => _loading = true);
    final user = _auth.currentUser;
    if (user == null) {
      setState(() => _loading = false);
      return;
    }

    try {
      final vehiclesSnap = await _database.child("vehicles/${user.uid}").get();

      if (vehiclesSnap.exists && vehiclesSnap.value != null) {
        final Map<dynamic, dynamic> vehiclesData =
        Map<dynamic, dynamic>.from(vehiclesSnap.value as Map);
        final List<Map<String, dynamic>> loadedVehicles = [];

        for (var entry in vehiclesData.entries) {
          final vehicleId = entry.key.toString();
          final vData = Map<String, dynamic>.from(entry.value as Map);

          final timestamp = (vData['timestamp'] ?? '') as String;
          final speed = vData['speed']?.toString() ?? '0';

          final alertsSnap =
          await _database.child("alerts/${user.uid}/$vehicleId").get();
          int alertCount = 0;
          if (alertsSnap.exists && alertsSnap.value != null) {
            final alertMap =
            Map<dynamic, dynamic>.from(alertsSnap.value as Map);
            alertCount = alertMap.length;
          }

          loadedVehicles.add({
            'id': vehicleId,
            'name': vData['name'] ?? 'Unnamed',
            'model': vData['model'] ?? 'N/A',
            'speed': speed,
            'timestamp': timestamp,
            'alertCount': alertCount,
            'status': _checkIfOnline(timestamp),
          });
        }

        setState(() {
          _vehicles = loadedVehicles;
          _loading = false;
        });
      } else {
        setState(() {
          _vehicles = [];
          _loading = false;
        });
      }
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading data: $e')),
        );
      }
    }
  }

  String _checkIfOnline(String timestamp) {
    if (timestamp.isEmpty) return "Offline";
    try {
      final time = DateTime.parse(timestamp);
      final diff = DateTime.now().difference(time).inMinutes;
      return diff <= 2 ? "Online" : "Offline";
    } catch (_) {
      return "Offline";
    }
  }

  Future<void> _exportFleetPDF() async {
    try {
      final pdf = pw.Document();
      final roboto = pw.Font.ttf(
        await rootBundle.load("assets/fonts/Roboto-Regular.ttf"),
      );

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (pw.Context context) => [
            pw.Center(
              child: pw.Text(
                "Fleet Manager Report",
                style: pw.TextStyle(
                  font: roboto,
                  fontSize: 22,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.SizedBox(height: 10),
            pw.Table.fromTextArray(
              headers: [
                "Vehicle",
                "Model",
                "Speed (km/h)",
                "Status",
                "Last Update",
                "Alerts"
              ],
              data: _vehicles.map((v) {
                return [
                  v['name'],
                  v['model'],
                  v['speed'],
                  v['status'],
                  v['timestamp'].isEmpty
                      ? 'N/A'
                      : DateFormat('yyyy-MM-dd HH:mm')
                      .format(DateTime.parse(v['timestamp'])),
                  v['alertCount'].toString(),
                ];
              }).toList(),
              headerStyle: pw.TextStyle(
                font: roboto,
                fontWeight: pw.FontWeight.bold,
              ),
              cellStyle: pw.TextStyle(font: roboto),
              border: pw.TableBorder.all(width: 0.5, color: PdfColors.grey),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.lightBlue100,
              ),
            ),
            pw.SizedBox(height: 20),
            pw.Text(
              "Generated on: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}",
              style: pw.TextStyle(font: roboto, fontSize: 10),
            ),
          ],
        ),
      );

      final dir = await getApplicationDocumentsDirectory();
      final file = File(
          "${dir.path}/fleet_report_${DateTime.now().millisecondsSinceEpoch}.pdf");
      await file.writeAsBytes(await pdf.save());

      setState(() => _lastGeneratedPdf = file);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("PDF saved to: ${file.path}")),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error generating PDF: $e")),
        );
      }
    }
  }

  Future<void> _shareFleetPDF() async {
    if (_lastGeneratedPdf == null || !_lastGeneratedPdf!.existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please generate the report first before sharing."),
        ),
      );
      return;
    }

    try {
      await Share.shareXFiles(
        [XFile(_lastGeneratedPdf!.path)],
        text: '📄 Fleet Manager Report — generated by Vehicle Tracking App',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text("Error sharing file: $e")),
        );
      }
    }
  }

  // ---------------------------------------------------------
  // ✅ REPLACED _onOptimizeRoute FUNCTION
  // ---------------------------------------------------------
  Future<void> _onOptimizeRoute(String vehicleId, String vehicleName) async {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OptimizeRouteScreen(
          vehicleId: vehicleId,
          vehicleName: vehicleName,
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    final isOnline = status == "Online";
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isOnline ? Colors.green.shade50 : Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isOnline ? Colors.green : Colors.red,
          width: 1,
        ),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: isOnline ? Colors.green.shade800 : Colors.red.shade800,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildChip(String label, Color bg, {Color? textColor}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label,
        style: TextStyle(
            color: textColor ?? Colors.white, fontWeight: FontWeight.w600),
      ),
    );
  }

  // ---------------------------------------------------------
  // Vehicle Card UI
  // ---------------------------------------------------------
  Widget _buildVehicleCard(Map<String, dynamic> v) {
    final speed = v['speed']?.toString() ?? '0';
    final alertCount = (v['alertCount'] ?? 0) as int;
    final status = v['status'] as String;
    final lastUpdate = (v['timestamp'] as String?) ?? '';

    String formattedTime = 'N/A';
    if (lastUpdate.isNotEmpty) {
      try {
        formattedTime =
            DateFormat('yyyy-MM-dd HH:mm').format(DateTime.parse(lastUpdate));
      } catch (_) {}
    }

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    v['name'] ?? 'Unnamed',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                _buildStatusBadge(status),
              ],
            ),

            const SizedBox(height: 8),

            Row(
              children: [
                Text('Model: ${v['model'] ?? 'N/A'}',
                    style: const TextStyle(color: Colors.black87)),
                const SizedBox(width: 12),
                Text('Last: $formattedTime',
                    style: const TextStyle(color: Colors.grey)),
              ],
            ),

            const SizedBox(height: 12),

            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildChip('Speed: $speed km/h', kPrimaryColor),
                  const SizedBox(width: 8),
                  _buildChip('Alerts: $alertCount', Colors.orange),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // ---------------------------------------------------------
            // ✅ REPLACED ONLY THIS OPTIMIZE BUTTON
            // ---------------------------------------------------------
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('View Route'),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              RouteHistoryScreen(vehicleId: v['id']),
                        ),
                      );
                    },
                  ),
                  const SizedBox(width: 8),

                  /// NEW OPTIMIZE BUTTON
                  TextButton.icon(
                    icon: const Icon(Icons.tune),
                    label: const Text('Optimize'),
                    onPressed: () =>
                        _onOptimizeRoute(v['id'], v['name']),
                  ),

                  const SizedBox(width: 8),
                  TextButton.icon(
                    icon: const Icon(Icons.history),
                    label: const Text('View Alerts'),
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              AlertHistoryScreen(vehicleId: v['id']),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onRefresh() async {
    await _fetchFleetData();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Fleet Manager Dashboard'),
        backgroundColor: kPrimaryColor,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
            tooltip: "Export Fleet Report as PDF",
            onPressed: _vehicles.isEmpty ? null : _exportFleetPDF,
          ),
          IconButton(
            icon: const Icon(Icons.share, color: Colors.white),
            tooltip: "Share Fleet Report",
            onPressed: _shareFleetPDF,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _vehicles.isEmpty
          ? Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('No vehicles found.',
                style: TextStyle(fontSize: 16)),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              onPressed: _fetchFleetData,
            ),
          ],
        ),
      )
          : RefreshIndicator(
        onRefresh: _onRefresh,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Text(
                'Managed Vehicles (${_vehicles.length})',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 8),
            ..._vehicles.map((v) => _buildVehicleCard(v)).toList(),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
