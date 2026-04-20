import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/services/firebase_auth_service.dart';

class AuthController {
  final FirebaseAuthService _authService = FirebaseAuthService();

  Future<User?> registerUser(String email, String password) async {
    return await _authService.register(email,password);
  }

  Future<User?> loginUser(String email, String password) async {
    return await _authService.login(email, password);
  }

  Future<void> logoutUser() async {
    await _authService.logout();
  }

  Future<User?> googleSignIn() => _authService.signInWithGoogle();
  Future<void> verifyPhone(String phone, Function(String) codeSent,
      Function(String) onError) =>
      _authService.verifyPhoneNumber(
          phone: phone, codeSent: codeSent, onError: onError);
  Future<User?> verifyOtp(String id, String code) =>
      _authService.verifyOtp(id, code);

  // Reset Password Function
 Future<void> resetPassword(String email) async {
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      print('Password Reset Error: ${e.message}');
      rethrow;
    }
 }
}

