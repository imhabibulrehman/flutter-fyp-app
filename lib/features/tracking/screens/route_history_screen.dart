import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:vehicle_tracking_app/core/constants/app_theme.dart';
import 'package:intl/intl.dart';

class RouteHistoryScreen extends StatefulWidget {
  final String vehicleId;

  const RouteHistoryScreen({
    super.key,
    required this.vehicleId,
  });

  @override
  State<RouteHistoryScreen> createState() => _RouteHistoryScreenState();
}

class _RouteHistoryScreenState extends State<RouteHistoryScreen>
    with TickerProviderStateMixin {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  late final DatabaseReference _db;
  List<LatLng> _points = [];
  List<Map<String, dynamic>> _rawEntries = [];

  bool _loading = true;

  double _totalDistance = 0.0;
  String _startTime = "-";
  String _endTime = "-";

  // Animation
  AnimationController? _animationController;
  Animation<LatLng>? _markerAnimation;
  LatLng? _animatedPosition;

  final MapController _mapController = MapController();

  @override
  void initState() {
    super.initState();

    _db = FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL:
      'https://vehicletrackingapp-1ee05-default-rtdb.asia-southeast1.firebasedatabase.app',
    ).ref();

    _loadRouteHistory();
  }

  @override
  void dispose() {
    _animationController?.dispose();
    super.dispose();
  }

  /// Load Firebase Route History
  Future<void> _loadRouteHistory() async {
    final user = _auth.currentUser;
    if (user == null) {
      setState(() => _loading = false);
      return;
    }

    try {
      final snapshot =
      await _db.child("history/${user.uid}/${widget.vehicleId}").get();

      if (!snapshot.exists || snapshot.value == null) {
        setState(() => _loading = false);
        return;
      }

      final raw = snapshot.value;
      final List<Map<String, dynamic>> cleaned = [];
      final List<LatLng> points = [];

      if (raw is Map) {
        raw.forEach((key, value) {
          _parseEntry(value, cleaned, points);
        });
      } else if (raw is List) {
        for (var value in raw) {
          _parseEntry(value, cleaned, points);
        }
      }

      // Sort by timestamp
      cleaned.sort((a, b) =>
          (a["timestamp"] ?? "").compareTo(b["timestamp"] ?? ""));

      if (cleaned.isNotEmpty) {
        _startTime = cleaned.first["timestamp"] ?? "-";
        _endTime = cleaned.last["timestamp"] ?? "-";

        _totalDistance = _calculateDistance(points);
      }

      if (mounted) {
        setState(() {
          _rawEntries = cleaned;
          _points = points;
          _loading = false;
          if (_points.isNotEmpty) _animatedPosition = _points.first;
        });
      }
    } catch (e) {
      debugPrint("Route History Load Error: $e");

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Error loading route history")),
        );
        setState(() => _loading = false);
      }
    }
  }

  void _parseEntry(dynamic value, List<Map<String, dynamic>> rawList,
      List<LatLng> points) {
    if (value == null) return;

    try {
      final entry = Map<String, dynamic>.from(value);

      final lat = (entry["latitude"] as num?)?.toDouble();
      final lng = (entry["longitude"] as num?)?.toDouble();

      if (lat == null || lng == null) return;

      points.add(LatLng(lat, lng));
      rawList.add(entry);
    } catch (e) {
      debugPrint("Point parse error: $e");
    }
  }

  double _calculateDistance(List<LatLng> list) {
    double distance = 0.0;
    if (list.length < 2) return 0.0;

    final dist = Distance();

    for (int i = 0; i < list.length - 1; i++) {
      distance += dist.as(LengthUnit.Kilometer, list[i], list[i + 1]);
    }

    return distance;
  }

  String _formatDate(String raw) {
    if (raw == "-") return "-";
    try {
      final dt = DateTime.parse(raw);
      return DateFormat("dd MMM, hh:mm a").format(dt);
    } catch (_) {
      return raw;
    }
  }

  Widget _buildBottomCard() {
    if (_points.isEmpty) return const SizedBox();

    return Positioned(
      bottom: 80,
      left: 16,
      right: 16,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.92),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "Route Summary",
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: kPrimaryColor,
              ),
            ),
            const SizedBox(height: 8),
            _buildRow("Total Points:", _points.length.toString()),
            _buildRow("Total Distance:", "${_totalDistance.toStringAsFixed(2)} km"),
            _buildRow("Start Time:", _formatDate(_startTime)),
            _buildRow("End Time:", _formatDate(_endTime)),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(fontSize: 14, color: Colors.black87)),
          Text(value,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildPolyline() {
    if (_points.length < 2) return const SizedBox();
    return PolylineLayer(
      polylines: [
        Polyline(
          points: _points,
          strokeWidth: 4,
          color: Colors.green,
        )
      ],
    );
  }

  Widget _buildMarkers() {
    if (_points.length < 2) return const SizedBox();
    List<Marker> markers = [
      Marker(
        point: _points.first,
        width: 40,
        height: 40,
        child: const Icon(Icons.flag, color: Colors.greenAccent, size: 36),
      ),
      Marker(
        point: _points.last,
        width: 50,
        height: 50,
        child: const Icon(Icons.location_pin, color: Colors.red, size: 45),
      ),
    ];

    // Animated Marker
    if (_animatedPosition != null) {
      markers.add(
        Marker(
          point: _animatedPosition!,
          width: 45,
          height: 45,
          child: const Icon(Icons.directions_car, color: Colors.blue, size: 36),
        ),
      );
    }

    return MarkerLayer(markers: markers);
  }

  void _playRouteAnimation() {
    if (_points.length < 2) return;

    _animationController?.dispose();

    _animationController =
        AnimationController(vsync: this, duration: Duration(seconds: _points.length));

    int index = 0;

    _animationController!.addListener(() {
      if (index >= _points.length - 1) return;

      double t = _animationController!.value * (_points.length - 1);
      int startIndex = t.floor();
      int endIndex = t.ceil();

      if (endIndex >= _points.length) return;

      final LatLng start = _points[startIndex];
      final LatLng end = _points[endIndex];

      double localT = t - startIndex;

      setState(() {
        _animatedPosition = LatLng(
          start.latitude + (end.latitude - start.latitude) * localT,
          start.longitude + (end.longitude - start.longitude) * localT,
        );

        _mapController.move(_animatedPosition!, 16);
      });
    });

    _animationController!.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        backgroundColor: kPrimaryColor,
        title: const Text("Route History"),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _points.isEmpty
          ? const Center(
        child: Text(
          "No route history found.",
          style: TextStyle(fontSize: 16),
        ),
      )
          : Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _points.last,
              initialZoom: 15,
            ),
            children: [
              TileLayer(
                urlTemplate:
                "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
              ),
              _buildPolyline(),
              _buildMarkers(),
            ],
          ),

          /// Bottom Summary Card
          _buildBottomCard(),

          /// Play Animation Button
          Positioned(
            bottom: 16,
            left: 16,
            right: 16,
            child: ElevatedButton.icon(
              onPressed: _playRouteAnimation,
              icon: const Icon(Icons.play_arrow),
              label: const Text("Play Route Animation"),
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimaryColor,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
