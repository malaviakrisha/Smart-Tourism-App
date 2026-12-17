import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'services/backend_auth_service.dart';

const registrationRoles = {'tourist': 'Traveller', 'artist': 'Artist'};

String? profileError({
  required String role,
  required String name,
  required String phone,
}) {
  if (!registrationRoles.containsKey(role)) {
    return 'Choose a public account type.';
  }
  if (name.trim().isEmpty || name.trim().length > 100) {
    return 'Enter your name (up to 100 characters).';
  }
  final digits = phone.replaceAll(RegExp('[^0-9]'), '');
  if (phone.trim().isNotEmpty &&
      (!RegExp(r'^[0-9+() -]+$').hasMatch(phone) ||
          digits.length < 7 ||
          digits.length > 15 ||
          phone.length > 32)) {
    return 'Enter a phone number with 7–15 digits, or leave it blank.';
  }
  return null;
}

class AuthService {
  static final provisioning = ValueNotifier(false);
  FirebaseAuth get _auth => FirebaseAuth.instance;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<String?> signUp({
    required String email,
    required String password,
    required String role,
    required String name,
    required String phone,
  }) async {
    final problem = profileError(role: role, name: name, phone: phone);
    if (problem != null) return problem;
    provisioning.value = true;
    try {
      final result = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = result.user;
      if (user == null) {
        return 'Please sign in and finish creating your profile.';
      }
      return await finishProfile(
        user.uid,
        role: role,
        name: name,
        phone: phone,
      );
    } on FirebaseAuthException catch (error) {
      return error.message ?? 'Could not create the account. Please retry.';
    } catch (_) {
      return 'Could not create the account. Check your connection and retry.';
    } finally {
      provisioning.value = false;
    }
  }

  /// A signup can create the Firebase identity before completing the profile.
  /// A retry only creates a missing document and never replaces a role.
  Future<String?> finishProfile(
    String uid, {
    required String role,
    required String name,
    required String phone,
  }) async {
    final problem = profileError(role: role, name: name, phone: phone);
    if (problem != null) return problem;
    final user = _auth.currentUser;
    if (user == null || user.uid != uid) return 'Sign in again to continue.';
    final db = FirebaseFirestore.instance;
    final ref = db.collection('users').doc(uid);
    try {
      await db.runTransaction((tx) async {
        final existing = await tx.get(ref);
        if (existing.exists) return;
        if (_auth.currentUser?.uid != uid) throw StateError('Account changed');
        tx.set(ref, {
          'uid': uid,
          'email': user.email ?? '',
          'name': name.trim(),
          'phone': phone.trim(),
          'role': role,
          'createdAt': FieldValue.serverTimestamp(),
          'plan': 'free',
          'isPaid': false,
          'paidAt': null,
          'planDurationDays': 30,
        });
      });
      return null;
    } catch (_) {
      return 'Your account exists. Reconnect to finish setting up your profile.';
    }
  }

  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      return null;
    } on FirebaseAuthException catch (error) {
      return error.message ??
          'Could not sign in. Check your details and retry.';
    } catch (_) {
      return 'Could not sign in. Check your connection and retry.';
    }
  }

  Future<void> signOut() async {
    try {
      await BackendAuthService.instance.logout();
    } finally {
      await _auth.signOut();
    }
  }
}
