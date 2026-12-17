import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../auth.dart';

class AccountProfile {
  const AccountProfile({
    required this.uid,
    required this.name,
    required this.phone,
    required this.email,
    required this.role,
  });

  final String uid, name, phone, email, role;

  AccountProfile edited({required String name, required String phone}) =>
      AccountProfile(
        uid: uid,
        name: name.trim(),
        phone: phone.trim(),
        email: email,
        role: role,
      );

  Map<String, String> get editableFields => {'name': name, 'phone': phone};

  static String? validateName(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return 'Enter your name.';
    if (value.length > 100) return 'Use 100 characters or fewer.';
    return null;
  }

  static String? validatePhone(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return null;
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'^\+?[0-9() -]+$').hasMatch(value) ||
        digits.length < 7 ||
        digits.length > 15 ||
        value.length > 24) {
      return 'Use 7 to 15 digits, including your country code if needed.';
    }
    return null;
  }
}

abstract interface class ProfileStore {
  String? get currentUid;
  Stream<String?> get accountChanges;
  Future<AccountProfile> load(String uid);
  Future<void> save(AccountProfile profile);
  Future<void> signOut();
}

class FirebaseProfileStore implements ProfileStore {
  const FirebaseProfileStore();

  @override
  String? get currentUid => FirebaseAuth.instance.currentUser?.uid;

  @override
  Stream<String?> get accountChanges => FirebaseAuth.instance
      .authStateChanges()
      .map((user) => user?.uid)
      .distinct();

  void _requireAccount(String uid) {
    if (uid != currentUid) throw StateError('Account changed');
  }

  @override
  Future<AccountProfile> load(String uid) async {
    _requireAccount(uid);
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .get();
    _requireAccount(uid);
    final data = doc.data();
    if (data == null) throw StateError('Missing profile');
    String field(String key) =>
        data[key] is String ? (data[key] as String).trim() : '';
    return AccountProfile(
      uid: uid,
      name: field('name'),
      email: field('email'),
      phone: field('phone'),
      role: field('role'),
    );
  }

  @override
  Future<void> save(AccountProfile profile) async {
    _requireAccount(profile.uid);
    if (AccountProfile.validateName(profile.name) != null ||
        AccountProfile.validatePhone(profile.phone) != null) {
      throw ArgumentError('Invalid profile');
    }
    // update, not set: never recreate a deleted profile or overwrite its role.
    await FirebaseFirestore.instance
        .collection('users')
        .doc(profile.uid)
        .update(profile.editableFields);
    _requireAccount(profile.uid);
  }

  @override
  Future<void> signOut() => AuthService().signOut();
}
