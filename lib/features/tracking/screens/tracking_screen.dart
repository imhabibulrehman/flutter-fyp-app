import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:vehicle_tracking_app/core/constants/app_theme.dart';
import 'package:geolocator/geolocator.dart';
import '../../dashboard/screens/manager_dashboard_screen.dart';
import 'geofence_setup_screen.dart';
import 'alert_history_screen.dart';
import 'route_history_screen.dart';

class LatLngTween extends Tween<LatLng> {
  LatLngTween({required LatLng begin, required LatLng end})
      : super(begin: begin, end: end);

  @override
  LatLng lerp(double t) {
    return LatLng(
      begin!.latitude + (end!.latitude - begin!.latitude) * t,
      begin!.longitude + (end!.longitude - begin!.longitude) * t,
    );
  }
}

class TrackingScreen extends StatefulWidget {
  final String vehicleId;

  const TrackingScreen({super.key, required this.vehicleId});

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen>
    with TickerProviderStateMixin {
  final _auth = FirebaseAuth.instance;
  late DatabaseReference _database;
  final MapController _mapController = MapController();

  LatLng? _vehiclePosition;
  Map<String, dynamic>? _vehicleDetails;

  List<LatLng> _vehicleRoute = [];

  // Geofence
  LatLng? _geofenceCenter;
  double? _geofenceRadius;
  bool _alertShown = false;

  // Speed
  final double _speedLimit = 80.0;
  bool _speedAlertShown = false;

  // Unauthorized Movement
  bool _unauthorizedAlertShown = false;
  bool _isVehicleMoving = false;
  final double _movementThreshold = 5.0;

  // Smooth Animation
  AnimationController? _markerAnimation;
  Animation<LatLng>? _positionAnimation;

  @override
  void initState() {
    super.initState();

    _database = FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL:
      'https://vehicletrackingapp-1ee05-default-rtdb.asia-southeast1.firebasedatabase.app',
    ).ref();

    final user = _auth.currentUser;
    if (user != null) {
      _listenVehicleUpdates(user.uid);
      _listenGeofence(user.uid);
      _startLocationStream(user.uid);
    }
  }

  void _listenVehicleUpdates(String userId) {
    _database.child('vehicles/$userId/${widget.vehicleId}').onValue.listen(
          (event) {
        if (!mounted) return;
        final data = event.snapshot.value;
        if (data != null) {
          final vehicleData = Map<String, dynamic>.from(data as Map);
          final newPosition = LatLng(
            vehicleData['latitude'] ?? 0.0,
            vehicleData['longitude'] ?? 0.0,
          );

          if (!_vehicleRoute.contains(newPosition)) {
            _vehicleRoute.add(newPosition);
          }

          if (_vehiclePosition != null) {
            _animateMarker(_vehiclePosition!, newPosition);
          }

          setState(() {
            _vehiclePosition = newPosition;
            _vehicleDetails = vehicleData;
          });

          _mapController.move(newPosition, 16);
        }
      },
    );
  }

  void _listenGeofence(String userId) {
    _database.child("geofences/$userId/${widget.vehicleId}").onValue.listen(
          (snap) {
        if (!mounted) return;
        if (snap.snapshot.value == null) return;

        final geoData = Map<String, dynamic>.from(snap.snapshot.value as Map);
        setState(() {
          _geofenceCenter = LatLng(geoData['lat'], geoData['lng']);
          _geofenceRadius = geoData['radius'].toDouble();
        });
      },
    );
  }

  void _startLocationStream(String userId) async {
    await Geolocator.requestPermission();

    Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    ).listen((position) {
      final newPosition = LatLng(position.latitude, position.longitude);
      final speedKmh = position.speed * 3.6;

      _database.child('vehicles/$userId/${widget.vehicleId}').update({
        'latitude': position.latitude,
        'longitude': position.longitude,
        'speed': speedKmh.toStringAsFixed(1),
        'timestamp': DateTime.now().toIso8601String(),
      });

      _database.child('history/$userId/${widget.vehicleId}').push().set({
        'latitude': position.latitude,
        'longitude': position.longitude,
        'speed': speedKmh.toStringAsFixed(1),
        'timestamp': DateTime.now().toIso8601String(),
      });

      _checkGeofence(newPosition);
      _checkSpeed(speedKmh);
      _checkUnauthorizedMovement(speedKmh);

      if (_vehiclePosition != null) {
        _animateMarker(_vehiclePosition!, newPosition);
      }

      setState(() {
        _vehiclePosition = newPosition;
        _vehicleRoute.add(newPosition);
      });

      _mapController.move(newPosition, 16);
    });
  }

  void _animateMarker(LatLng from, LatLng to) {
    _markerAnimation?.dispose();
    _markerAnimation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _positionAnimation = LatLngTween(begin: from, end: to).animate(
      CurvedAnimation(parent: _markerAnimation!, curve: Curves.easeInOut),
    )..addListener(() {
      setState(() {
        _vehiclePosition = _positionAnimation!.value;
      });
    });

    _markerAnimation!.forward();
  }

  // --------------------
  // Alerts
  // --------------------

  void _checkGeofence(LatLng pos) {
    if (_geofenceCenter == null || _geofenceRadius == null) return;

    final distance = Geolocator.distanceBetween(
      pos.latitude,
      pos.longitude,
      _geofenceCenter!.latitude,
      _geofenceCenter!.longitude,
    );

    if (distance > _geofenceRadius!) {
      if (!_alertShown) {
        _alertShown = true;
        _showGeofenceAlert();
        _logAlert("Vehicle exited geofence boundary");
      }
    } else {
      _alertShown = false;
    }
  }

  void _checkSpeed(double speed) {
    if (speed > _speedLimit) {
      if (!_speedAlertShown) {
        _speedAlertShown = true;
        _showSpeedAlert(speed);
        _logAlert("Speed exceeded ${speed.toStringAsFixed(1)} km/h");
      }
    } else {
      _speedAlertShown = false;
    }
  }

  void _checkUnauthorizedMovement(double speed) {
    if (speed > _movementThreshold && !_isVehicleMoving) {
      _isVehicleMoving = true;
      if (!_unauthorizedAlertShown) {
        _unauthorizedAlertShown = true;
        _showUnauthorizedMovementAlert(speed);
        _logAlert(
            "Unauthorized movement — moving at ${speed.toStringAsFixed(1)} km/h");
      }
    } else if (speed <= _movementThreshold) {
      _isVehicleMoving = false;
      _unauthorizedAlertShown = false;
    }
  }

  void _logAlert(String message) {
    final userId = _auth.currentUser!.uid;
    _database.child("alerts/$userId/${widget.vehicleId}").push().set({
      "timestamp": DateTime.now().toIso8601String(),
      "message": message,
    });
  }

  void _showGeofenceAlert() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("⚠ Geofence Alert"),
        content: const Text("Vehicle has exited the geofence area."),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK"),
          )
        ],
      ),
    );
  }

  void _showSpeedAlert(double speed) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("🚨 Speed Alert"),
        content: Text(
            "Vehicle speed is ${speed.toStringAsFixed(1)} km/h (Limit: $_speedLimit km/h)"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK"),
          )
        ],
      ),
    );
  }

  void _showUnauthorizedMovementAlert(double speed) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("🚨 Unauthorized Movement"),
        content:
        Text("Vehicle started moving at ${speed.toStringAsFixed(1)} km/h"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("OK"),
          )
        ],
      ),
    );
  }

  // Floating Grid Menu
  void _showFloatingGridMenu() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text("Actions"),
        content: SizedBox(
          height: 220,
          child: GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            children: [
              _gridButton(Icons.shield, "Set Geofence", () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        GeofenceSetupScreen(vehicleId: widget.vehicleId),
                  ),
                );
              }),
              _gridButton(Icons.history, "Alert History", () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        AlertHistoryScreen(vehicleId: widget.vehicleId),
                  ),
                );
              }),
              _gridButton(Icons.map, "Route History", () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        RouteHistoryScreen(vehicleId: widget.vehicleId),
                  ),
                );
              }),
              _gridButton(Icons.dashboard, "Manager Dashboard", () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const ManagerDashboardScreen(),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gridButton(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: kPrimaryColor),
          borderRadius: BorderRadius.circular(12),
          color: kPrimaryColor.withOpacity(0.1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 35, color: kPrimaryColor),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  // ---------------------------
  // Bottom Info Card
  // ---------------------------
  Widget _bottomInfoCard() {
    final speed = _vehicleDetails?['speed'] ?? "0.0";
    final time = _vehicleDetails?['timestamp'] ?? "N/A";
    final vehicleNo = _vehicleDetails?['vehicleNo'] ?? widget.vehicleId;

    return Positioned(
      bottom: 18,
      left: 15,
      right: 15,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.90),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.15),
              blurRadius: 10,
            )
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              "Vehicle Info",
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _infoItem("Speed", "$speed km/h"),
                _infoItem("Updated", time.toString().substring(11, 19)),
                _infoItem("Vehicle", vehicleNo),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoItem(String title, String value) {
    return Column(
      children: [
        Text(title, style: const TextStyle(fontSize: 13, color: Colors.grey)),
        const SizedBox(height: 4),
        Text(value,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black)),
      ],
    );
  }

  // ---------------------------

  @override
  void dispose() {
    _markerAnimation?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(
        title: const Text("Live Tracking"),
        backgroundColor: kPrimaryColor,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.grid_view, color: Colors.white),
            onPressed: _showFloatingGridMenu,
          ),
        ],
      ),
      body: _vehiclePosition == null
          ? const Center(child: CircularProgressIndicator())
          : Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _vehiclePosition!,
              initialZoom: 16,
            ),
            children: [
              TileLayer(
                urlTemplate:
                "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
              ),

              if (_geofenceCenter != null)
                CircleLayer(
                  circles: [
                    CircleMarker(
                      point: _geofenceCenter!,
                      useRadiusInMeter: true,
                      radius: _geofenceRadius ?? 0,
                      color: Colors.blue.withOpacity(0.2),
                      borderStrokeWidth: 2,
                      borderColor: Colors.blue,
                    ),
                  ],
                ),

              PolylineLayer(
                polylines: [
                  Polyline(
                    points: _vehicleRoute,
                    strokeWidth: 4,
                    color: Colors.redAccent,
                  ),
                ],
              ),

              MarkerLayer(
                markers: [
                  Marker(
                    point: _vehiclePosition!,
                    child: const Icon(Icons.location_pin,
                        color: Colors.red, size: 45),
                  ),
                ],
              ),
            ],
          ),

          // 🚗 Added Bottom Info Card
          _bottomInfoCard(),
        ],
      ),
    );
  }
}
