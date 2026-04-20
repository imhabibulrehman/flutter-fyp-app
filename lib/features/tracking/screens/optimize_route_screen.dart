import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:vehicle_tracking_app/core/constants/app_theme.dart';

class OptimizeRouteScreen extends StatefulWidget {
  final String vehicleId;
  final String vehicleName;

  const OptimizeRouteScreen({
    super.key,
    required this.vehicleId,
    required this.vehicleName,
  });

  @override
  State<OptimizeRouteScreen> createState() => _OptimizeRouteScreenState();
}

class _OptimizeRouteScreenState extends State<OptimizeRouteScreen> {
  final MapController _mapController = MapController();

  final List<LatLng> _waypoints = [];
  List<LatLng> _optimizedPoints = [];

  double _distanceKm = 0;
  double _durationMin = 0;
  double _fuelCost = 0;

  bool _isLoading = false;

  // ----------------------------------------------------
  // Load optimized route from Firestore when screen opens
  // ----------------------------------------------------
  @override
  void initState() {
    super.initState();
    _loadSavedRoute();
  }

  Future<void> _loadSavedRoute() async {
    final doc = await FirebaseFirestore.instance
        .collection('optimizedRoutes')
        .doc(widget.vehicleId)
        .get();

    if (!doc.exists) return;

    final data = doc.data()!;

    setState(() {
      _distanceKm = (data['distance_km'] ?? 0).toDouble();
      _durationMin = (data['duration_min'] ?? 0).toDouble();
      _fuelCost = (data['fuel_cost'] ?? 0).toDouble();

      // Load optimized route points
      final points = data['points'] as List<dynamic>;
      _optimizedPoints = points
          .map((p) => LatLng(p['lat'], p['lng']))
          .toList();
    });
  }

  // ----------------------------------------------------
  // Add waypoint on map tap
  // ----------------------------------------------------
  void _onMapTap(TapPosition tapPosition, LatLng point) {
    setState(() => _waypoints.add(point));
  }

  // ----------------------------------------------------
  // Route Optimization (Nearest Neighbor)
  // ----------------------------------------------------
  List<LatLng> _computeOptimizedRoute(List<LatLng> points) {
    if (points.length <= 1) return points;

    final remaining = List<LatLng>.from(points);
    final List<LatLng> route = [];

    LatLng current = remaining.removeAt(0);
    route.add(current);

    while (remaining.isNotEmpty) {
      remaining.sort((a, b) =>
          Distance().as(LengthUnit.Kilometer, current, a)
              .compareTo(Distance().as(LengthUnit.Kilometer, current, b)));

      current = remaining.removeAt(0);
      route.add(current);
    }

    return route;
  }

  // ----------------------------------------------------
  // Distance calculation
  // ----------------------------------------------------
  double _calculateDistance(List<LatLng> points) {
    double total = 0;
    final distance = Distance();

    for (int i = 0; i < points.length - 1; i++) {
      total += distance.as(
          LengthUnit.Kilometer, points[i], points[i + 1]);
    }
    return total;
  }

  // ----------------------------------------------------
  // Estimate time (minutes)
  // ----------------------------------------------------
  double _estimateDuration(double distanceKm) {
    double hours = distanceKm / 40; // Avg speed = 40 km/h
    return hours * 60;
  }

  // ----------------------------------------------------
  // Estimate fuel cost
  // ----------------------------------------------------
  double _estimateFuelCost(double distanceKm) {
    const fuelPrice = 280; // PKR
    const mileage = 16; // KM per liter
    double liters = distanceKm / mileage;
    return liters * fuelPrice;
  }

  // ----------------------------------------------------
  // SAVE optimized route to Firebase
  // ----------------------------------------------------
  Future<void> _saveOptimizedRoute() async {
    final userId = FirebaseAuth.instance.currentUser!.uid;

    final data = {
      'userId': userId, // REQUIRED FOR FIRESTORE RULES
      'vehicleId': widget.vehicleId,
      'vehicleName': widget.vehicleName,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
      'distance_km': _distanceKm,
      'duration_min': _durationMin,
      'fuel_cost': _fuelCost,
      'points': _optimizedPoints
          .map((p) => {'lat': p.latitude, 'lng': p.longitude})
          .toList(),
    };

    await FirebaseFirestore.instance
        .collection('optimizedRoutes')
        .doc(widget.vehicleId)
        .set(data);
  }

  // ----------------------------------------------------
  // RUN OPTIMIZATION
  // ----------------------------------------------------
  Future<void> _runOptimization() async {
    if (_waypoints.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Add at least 2 waypoints.")),
      );
      return;
    }

    setState(() => _isLoading = true);

    await Future.delayed(const Duration(milliseconds: 300));

    _optimizedPoints = _computeOptimizedRoute(_waypoints);
    _distanceKm = _calculateDistance(_optimizedPoints);
    _durationMin = _estimateDuration(_distanceKm);
    _fuelCost = _estimateFuelCost(_distanceKm);

    await _saveOptimizedRoute();

    setState(() => _isLoading = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          "Optimization saved! Distance: ${_distanceKm.toStringAsFixed(2)} km",
        ),
      ),
    );
  }

  // ----------------------------------------------------
  // Clear waypoints only (does NOT delete Firestore data)
  // ----------------------------------------------------
  void _clearAll() {
    setState(() {
      _waypoints.clear();
      _optimizedPoints.clear();
      _distanceKm = 0;
      _durationMin = 0;
      _fuelCost = 0;
    });
  }

  // ----------------------------------------------------
  // UI
  // ----------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Optimize Route — ${widget.vehicleName}"),
        backgroundColor: kPrimaryColor,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: LatLng(30.3753, 69.3451),
              initialZoom: 5,
              onTap: _onMapTap,
            ),
            children: [
              TileLayer(
                urlTemplate:
                "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
              ),

              // Waypoints
              MarkerLayer(
                markers: _waypoints
                    .map(
                      (w) => Marker(
                    point: w,
                    width: 30,
                    height: 30,
                    child: const Icon(
                      Icons.location_on,
                      color: Colors.red,
                      size: 32,
                    ),
                  ),
                )
                    .toList(),
              ),

              // Optimized route polyline
              if (_optimizedPoints.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: _optimizedPoints,
                      strokeWidth: 4,
                      color: Colors.greenAccent,
                    ),
                  ],
                ),
            ],
          ),

          // Bottom Information Card
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.95),
                boxShadow: const [
                  BoxShadow(
                      color: Colors.black26,
                      blurRadius: 8,
                      offset: Offset(0, -2)),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_distanceKm > 0)
                    Column(
                      children: [
                        Text(
                          "Distance: ${_distanceKm.toStringAsFixed(2)} km",
                          style: const TextStyle(fontSize: 16),
                        ),
                        Text(
                          "Estimated Time: ${_durationMin.toStringAsFixed(0)} min",
                          style: const TextStyle(fontSize: 16),
                        ),
                        Text(
                          "Fuel Cost: PKR ${_fuelCost.toStringAsFixed(0)}",
                          style: const TextStyle(fontSize: 16),
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),

                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          onPressed: _isLoading ? null : _runOptimization,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green.shade700,
                          ),
                          child: _isLoading
                              ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                              : const Text(
                            "Optimize Route",
                            style: TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: _clearAll,
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red.shade600),
                        child: const Icon(Icons.delete, color: Colors.white),
                      ),
                    ],
                  )
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
