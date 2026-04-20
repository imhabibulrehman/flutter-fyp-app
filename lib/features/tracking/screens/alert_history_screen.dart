// --- ALERT HISTORY SCREEN (FINAL, SAFE, OPTIMIZED) ---
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:intl/intl.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:vehicle_tracking_app/core/constants/app_theme.dart';
import 'package:share_plus/share_plus.dart';

class AlertHistoryScreen extends StatefulWidget {
  final String vehicleId;

  const AlertHistoryScreen({super.key, required this.vehicleId});

  @override
  State<AlertHistoryScreen> createState() => _AlertHistoryScreenState();
}

class _AlertHistoryScreenState extends State<AlertHistoryScreen> {
  final _auth = FirebaseAuth.instance;
  late DatabaseReference _db;

  bool _loading = true;
  List<Map<String, dynamic>> _alerts = [];

  File? _lastPdf;

  @override
  void initState() {
    super.initState();

    _db = FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL:
      'https://vehicletrackingapp-1ee05-default-rtdb.asia-southeast1.firebasedatabase.app',
    ).ref();

    _fetchAlerts();
  }

  // ------------------------------
  // 🔹 FETCH ALERTS SAFELY
  // ------------------------------
  Future<void> _fetchAlerts() async {
    final user = _auth.currentUser;
    if (user == null) {
      setState(() => _loading = false);
      return;
    }

    try {
      final snap =
      await _db.child("alerts/${user.uid}/${widget.vehicleId}").get();

      if (!snap.exists || snap.value == null) {
        setState(() => _loading = false);
        return;
      }

      final raw = snap.value;

      List<Map<String, dynamic>> loaded = [];

      if (raw is Map) {
        raw.forEach((key, value) {
          final item = Map<String, dynamic>.from(value);
          loaded.add({
            'timestamp': item['timestamp'] ?? '',
            'message': item['message'] ?? 'No message',
          });
        });
      }

      loaded.sort(
            (a, b) => b['timestamp'].compareTo(a['timestamp']),
      );

      setState(() {
        _alerts = loaded;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _loading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error loading alerts: $e")),
      );
    }
  }

  // ------------------------------
  // 🔹 EXPORT PDF SAFELY
  // ------------------------------
  Future<void> _exportPDF() async {
    try {
      final pdf = pw.Document();
      final roboto =
      pw.Font.ttf(await rootBundle.load("assets/fonts/Roboto-Regular.ttf"));

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          build: (ctx) => [
            pw.Center(
              child: pw.Text(
                "Geofence Alert Report",
                style: pw.TextStyle(
                  font: roboto,
                  fontSize: 22,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.SizedBox(height: 10),

            pw.Text("Vehicle ID: ${widget.vehicleId}",
                style: pw.TextStyle(font: roboto)),
            pw.SizedBox(height: 10),

            pw.Table.fromTextArray(
              headers: ["Date & Time", "Alert"],
              data: _alerts.map((alert) {
                final ts = alert['timestamp'];
                final dt = ts.isEmpty
                    ? "N/A"
                    : DateFormat('yyyy-MM-dd HH:mm:ss')
                    .format(DateTime.parse(ts));

                return [dt, alert['message']];
              }).toList(),
              headerStyle:
              pw.TextStyle(font: roboto, fontWeight: pw.FontWeight.bold),
              cellStyle: pw.TextStyle(font: roboto),
              border: pw.TableBorder.all(color: PdfColors.grey),
              headerDecoration:
              const pw.BoxDecoration(color: PdfColors.lightBlue100),
            ),

            pw.SizedBox(height: 12),
            pw.Text(
              "Generated: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}",
              style: pw.TextStyle(font: roboto, fontSize: 10),
            ),
          ],
        ),
      );

      final dir = await getApplicationDocumentsDirectory();
      final file = File("${dir.path}/Alerts_${widget.vehicleId}.pdf");

      await file.writeAsBytes(await pdf.save());

      setState(() => _lastPdf = file);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("PDF saved: ${file.path}")),
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("PDF Error: $e")),
      );
    }
  }

  // ------------------------------
  // 🔹 SHARE PDF SAFELY
  // ------------------------------
  Future<void> _sharePDF() async {
    if (_lastPdf == null || !_lastPdf!.existsSync()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Generate the PDF first.")),
      );
      return;
    }

    try {
      await Share.shareXFiles(
        [XFile(_lastPdf!.path)],
        text: "Geofence Alert Report",
      );
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Sharing Error: $e")),
      );
    }
  }

  // ------------------------------
  // 🔹 UI
  // ------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text('Alert History'),
        centerTitle: true,
        backgroundColor: kPrimaryColor,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
            onPressed: _alerts.isEmpty ? null : _exportPDF,
          ),
          IconButton(
            icon: const Icon(Icons.share, color: Colors.white),
            onPressed: _sharePDF,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _alerts.isEmpty
          ? const Center(child: Text("No alerts found."))
          : SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowColor:
          MaterialStateProperty.all(Colors.indigo.shade100),
          border: TableBorder.all(color: Colors.grey.shade300),
          columns: const [
            DataColumn(label: Text("Date & Time")),
            DataColumn(label: Text("Message")),
          ],
          rows: _alerts.map((alert) {
            final ts = alert['timestamp'];
            final dt = ts.isEmpty
                ? "N/A"
                : DateFormat('yyyy-MM-dd HH:mm:ss')
                .format(DateTime.parse(ts));

            return DataRow(
              cells: [
                DataCell(Text(dt)),
                DataCell(Text(alert['message'])),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}
