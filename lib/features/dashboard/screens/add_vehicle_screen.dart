import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:vehicle_tracking_app/core/constants/app_theme.dart';

class AddVehicleScreen extends StatefulWidget {
  const AddVehicleScreen({super.key});

  @override
  State<AddVehicleScreen> createState() => _AddVehicleScreenState();
}

class _AddVehicleScreenState extends State<AddVehicleScreen> {
  final _nameController = TextEditingController();
  final _modelController = TextEditingController();
  final _vehicleNoController = TextEditingController();
  bool _loading = false;

  final _auth = FirebaseAuth.instance;
  late DatabaseReference _database;

  @override
  void initState() {
    super.initState();
    _database = FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL:
      'https://vehicletrackingapp-1ee05-default-rtdb.asia-southeast1.firebasedatabase.app',
    ).ref();
  }

  void _addVehicle() async {
    final user = _auth.currentUser;
    if (user == null) return;

    final name = _nameController.text.trim();
    final model = _modelController.text.trim();
    final vehicleNo = _vehicleNoController.text.trim();

    if (name.isEmpty || model.isEmpty || vehicleNo.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('All fields are required')),
      );
      return;
    }

    setState(() => _loading = true);

    try {
      final vehicleRef = _database
          .child('vehicles')
          .child(user.uid)
          .push(); // ✅ Auto Unique ID for vehicle

      await vehicleRef.set({
        'name': name,
        'model': model,
        'vehicleNo': vehicleNo,
        'latitude': 0.0,
        'longitude': 0.0,
        'timestamp': DateTime.now().toString(),
      });

      if (!mounted) return;
      Navigator.pop(context, true); // ✅ Go back with success
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed: $e')),
      );
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Add Vehicle"),
        centerTitle: true,
        backgroundColor: kPrimaryColor,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      backgroundColor: kBackgroundColor,
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            TextField(
              controller: _nameController,
              decoration: kInputDecoration.copyWith(labelText: "Vehicle Name"),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _modelController,
              decoration: kInputDecoration.copyWith(labelText: "Model"),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _vehicleNoController,
              decoration: kInputDecoration.copyWith(labelText: "Vehicle No."),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _loading ? null : _addVehicle,
                child: _loading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text("Add Vehicle"),
              ),
            )
          ],
        ),
      ),
    );
  }
}
