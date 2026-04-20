import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
class FirebaseAuthService{
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Register user
Future<User?> register(String email, String password) async {
  try {
    final result = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password);
    return result.user;
  } on FirebaseAuthException catch (e) {
    print('Register Error: ${e.message}');
    return null;

  }
}

// Login user
Future<User?> login(String email, String password) async {
  try {
    final result = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password
    );
    return result.user;
  } on FirebaseAuthException catch (e) {
    print('Login Error: ${e.message}');
    return null;
  }
}

// Logout
Future<void> logout() async {
  await _auth.signOut();
}

// ---- Google Sign-In ----
  Future<User?> signInWithGoogle() async {
    try {
      final GoogleSignInAccount? gUser = await GoogleSignIn().signIn();
      if (gUser == null) return null;
      final GoogleSignInAuthentication gAuth = await gUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: gAuth.accessToken,
        idToken: gAuth.idToken,
      );
      final userCred = await _auth.signInWithCredential(credential);
      return userCred.user;
    } catch (e) {
      print('Google Sign-In Error: $e');
      return null;
    }
  }

  // ---- Phone Number Verification + OTP ----
  Future<void> verifyPhoneNumber({
    required String phone,
    required Function(String verificationId) codeSent,
    required Function(String error) onError,
  }) async {
    await _auth.verifyPhoneNumber(
      phoneNumber: phone,
      verificationCompleted: (credential) async =>
      await _auth.signInWithCredential(credential),
      verificationFailed: (e) => onError(e.message ?? 'Verification failed'),
      codeSent: (verificationId, _) => codeSent(verificationId),
      codeAutoRetrievalTimeout: (_) {},
    );
  }

  Future<User?> verifyOtp(String verificationId, String smsCode) async {
    final credential = PhoneAuthProvider.credential(
      verificationId: verificationId,
      smsCode: smsCode,
    );
    final result = await _auth.signInWithCredential(credential);
    return result.user;
  }
}