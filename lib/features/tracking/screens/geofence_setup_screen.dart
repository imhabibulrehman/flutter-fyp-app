import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:geolocator/geolocator.dart';
import 'package:vehicle_tracking_app/core/constants/app_theme.dart';

class GeofenceSetupScreen extends StatefulWidget {
  final String vehicleId;
  const GeofenceSetupScreen({super.key, required this.vehicleId});

  @override
  State<GeofenceSetupScreen> createState() => _GeofenceSetupScreenState();
}

class _GeofenceSetupScreenState extends State<GeofenceSetupScreen> {
  double _radius = 200;
  LatLng? _selectedCenter;
  bool _isSaving = false;

  final MapController _mapController = MapController();
  final user = FirebaseAuth.instance.currentUser;

  late DatabaseReference _database;

  @override
  void initState() {
    super.initState();

    try {
      _database = FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL:
        'https://vehicletrackingapp-1ee05-default-rtdb.asia-southeast1.firebasedatabase.app',
      ).ref();
    } catch (e) {
      debugPrint("Firebase init error: $e");
    }
  }

  /// -------------------------------------------------------------
  /// 1️⃣ Safely get current GPS location
  /// -------------------------------------------------------------
  Future<void> _setCurrentLocation() async {
    try {
      final permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Location permission denied")),
        );
        return;
      }

      final pos = await Geolocator.getCurrentPosition()
          .catchError((error) => throw ("GPS error: $error"));

      setState(() {
        _selectedCenter = LatLng(pos.latitude, pos.longitude);
      });

      _mapController.move(_selectedCenter!, 16);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Location error: $e")),
      );
    }
  }

  /// -------------------------------------------------------------
  /// 2️⃣ Save geofence with FULL error-handling
  /// -------------------------------------------------------------
  Future<void> _saveGeofence() async {
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Authentication error")),
      );
      return;
    }

    if (_selectedCenter == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Tap on map to set location")),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      await _database
          .child("geofences/${user!.uid}/${widget.vehicleId}")
          .set({
        "lat": _selectedCenter!.latitude,
        "lng": _selectedCenter!.longitude,
        "radius": _radius,
      }).catchError((error) {
        throw ("Firebase write failed: $error");
      });

      if (!mounted) return;

      setState(() => _isSaving = false);
      Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Geofence saved successfully")),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Error saving geofence: $e")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Set Geofence"),
        centerTitle: true,
        backgroundColor: kPrimaryColor,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),

      /// -------------------------------------------------------------
      /// 3️⃣ UI with safe tap handler
      /// -------------------------------------------------------------
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: const LatLng(31.5204, 74.3587),
                initialZoom: 14,
                onTap: (tapPosition, point) {
                  try {
                    if (!mounted) return;

                    setState(() {
                      _selectedCenter = point;
                    });
                  } catch (e) {
                    debugPrint("Map tap error: $e");
                  }
                },
              ),
              children: [
                TileLayer(
                  urlTemplate:
                  "https://tile.openstreetmap.org/{z}/{x}/{y}.png",
                ),

                if (_selectedCenter != null)
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: _selectedCenter!,
                        radius: _radius,
                        useRadiusInMeter: true,
                        color: Colors.blue.withOpacity(0.2),
                        borderColor: Colors.blue,
                        borderStrokeWidth: 2,
                      ),
                    ],
                  ),

                if (_selectedCenter != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: _selectedCenter!,
                        width: 40,
                        height: 40,
                        child: const Icon(
                          Icons.location_on,
                          size: 40,
                          color: Colors.redAccent,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),

          /// -------------------------------------------------------------
          /// 4️⃣ Controls Area (unchanged but safer)
          /// -------------------------------------------------------------
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                const Text("Boundary Radius:"),

                Slider(
                  value: _radius,
                  min: 100,
                  max: 2000,
                  divisions: 19,
                  label: "${_radius.toInt()} m",
                  onChanged: (v) {
                    try {
                      setState(() => _radius = v);
                    } catch (_) {}
                  },
                ),

                ElevatedButton.icon(
                  icon: const Icon(Icons.my_location),
                  label: const Text("Use Current Location"),
                  onPressed: _setCurrentLocation,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPrimaryColor,
                  ),
                ),

                const SizedBox(height: 10),

                ElevatedButton(
                  onPressed: _isSaving ? null : _saveGeofence,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPrimaryColor,
                  ),
                  child: _isSaving
                      ? const CircularProgressIndicator(
                    color: Colors.white,
                  )
                      : const Text("Save Geofence"),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
