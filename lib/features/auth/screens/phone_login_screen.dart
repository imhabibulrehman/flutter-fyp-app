import 'package:flutter/material.dart';
import '../controllers/auth_controller.dart';
import '../../dashboard/screens/dashboard_screen.dart';
import 'package:vehicle_tracking_app/core/constants/app_theme.dart';

class PhoneLoginScreen extends StatefulWidget {
  const PhoneLoginScreen({super.key});
  @override
  State<PhoneLoginScreen> createState() => _PhoneLoginScreenState();
}

class _PhoneLoginScreenState extends State<PhoneLoginScreen> {
  final _authController = AuthController();
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();
  String? _verificationId;
  bool _codeSent = false;

  void _sendCode() {
    _authController.verifyPhone(
      _phoneCtrl.text.trim(),
          (id) => setState(() {
        _verificationId = id;
        _codeSent = true;
      }),
          (error) => ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error))),
    );
  }

  void _verifyOtp() async {
    if (_verificationId == null) return;
    final user =
    await _authController.verifyOtp(_verificationId!, _otpCtrl.text.trim());
    if (user != null && mounted) {
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => const DashboardScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackgroundColor,
      appBar: AppBar(title: const Text('Phone Login'),
        centerTitle: true,
        backgroundColor: kPrimaryColor,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            TextField(
              controller: _phoneCtrl,
              decoration: kInputDecoration.copyWith(labelText: '+92 Phone Number'),
            ),
            const SizedBox(height: 16),
            if (_codeSent)
              TextField(
                controller: _otpCtrl,
                decoration: kInputDecoration.copyWith(labelText: 'Enter OTP'),
              ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _codeSent ? _verifyOtp : _sendCode,
              child: Text(_codeSent ? 'Verify OTP' : 'Send Code'),
            ),
          ],
        ),
      ),
    );
  }
}
