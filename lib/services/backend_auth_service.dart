import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'trip_query.dart';

/// Public routing configuration only. Never put a signing key in --dart-define.
Uri backendEndpoint(
  String path, {
  String address = const String.fromEnvironment('BACKEND_URL'),
  bool release = kReleaseMode,
}) {
  final text = address.trim().isEmpty && !release
      ? 'http://127.0.0.1:7860'
      : address.trim();
  final base = Uri.tryParse(text);
  if (base == null ||
      !{'http', 'https'}.contains(base.scheme) ||
      base.host.isEmpty ||
      base.userInfo.isNotEmpty ||
      base.hasQuery ||
      base.hasFragment ||
      (release &&
          (base.scheme != 'https' ||
              const {
                'localhost',
                '127.0.0.1',
                '0.0.0.0',
                '::1',
              }.contains(base.host)))) {
    throw const TripFailure(
      'Trip search is not configured. Check the backend address.',
    );
  }
  return base.replace(
    path: '${base.path.replaceFirst(RegExp(r"/+$"), "")}/api/v1/$path',
  );
}

typedef _Session = ({String uid, String token, DateTime expiry});

/// Keep the short-lived bearer in memory only. It is bound to one Firebase UID.
/// A device restart or account switch requires a fresh Firebase exchange.
class BackendAuthService {
  BackendAuthService({
    required String? Function() uid,
    required Future<String?> Function() firebaseToken,
    required http.Client client,
    DateTime Function() now = DateTime.now,
  }) : _uid = uid,
       _firebaseToken = firebaseToken,
       _client = client,
       _now = now;

  static final BackendAuthService instance = BackendAuthService(
    uid: () => FirebaseAuth.instance.currentUser?.uid,
    firebaseToken: () async =>
        FirebaseAuth.instance.currentUser?.getIdToken(true),
    client: http.Client(),
  );

  final String? Function() _uid;
  final Future<String?> Function() _firebaseToken;
  final http.Client _client;
  final DateTime Function() _now;
  _Session? _session;
  Future<_Session>? _refresh;
  String? _activeUid;
  int _epoch = 0;

  static const _signIn = TripFailure('Please sign in again to plan your trip.');

  void bind(String? uid) {
    if (uid != _activeUid) {
      _epoch++;
      _activeUid = uid;
      _session = null;
      _refresh = null;
    }
  }

  void _check(String uid, int epoch) {
    if (_uid() != uid || _activeUid != uid || epoch != _epoch) throw _signIn;
  }

  Future<_Session> _exchange(String uid, int epoch) async {
    _check(uid, epoch);
    final firebase = await _firebaseToken().timeout(const Duration(seconds: 6));
    _check(uid, epoch);
    if (firebase == null || firebase.isEmpty) throw _signIn;
    final response = await _client
        .post(
          backendEndpoint('auth/login'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({'firebase_token': firebase}),
        )
        .timeout(const Duration(seconds: 8));
    _check(uid, epoch);
    if (response.statusCode == 401 || response.statusCode == 403) throw _signIn;
    if (response.statusCode != 200) {
      throw const TripFailure(
        'The sign-in server is unavailable. Please retry.',
      );
    }
    try {
      // The API verifies signatures. Parsing here only manages expiry and UID.
      final token = (jsonDecode(response.body) as Map)['token'] as String;
      final parts = token.split('.');
      if (parts.length != 3) throw _signIn;
      final payload =
          jsonDecode(
                utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
              )
              as Map;
      final expiry = DateTime.fromMillisecondsSinceEpoch(
        (payload['exp'] as int) * 1000,
      );
      if (payload['sub'] != uid || !expiry.isAfter(_now())) throw _signIn;
      return _session = (uid: uid, token: token, expiry: expiry);
    } on FormatException {
      throw _signIn;
    } on TypeError {
      throw _signIn;
    } on ArgumentError {
      throw _signIn;
    }
  }

  Future<_Session> _validSession(String uid, int epoch) async {
    _check(uid, epoch);
    final current = _session;
    if (current != null &&
        current.uid == uid &&
        current.expiry.isAfter(_now().add(const Duration(seconds: 15)))) {
      return current;
    }
    _session = null;
    final pending = _refresh ??= _exchange(uid, epoch);
    try {
      return await pending;
    } finally {
      if (identical(_refresh, pending)) _refresh = null;
    }
  }

  Future<http.Response> postTrip(
    String uid,
    Map<String, dynamic> body,
    bool Function() current,
  ) async {
    if (_uid() != uid || !current()) throw _signIn;
    bind(uid);
    final epoch = _epoch;
    final url = backendEndpoint('itinerary/query');
    for (var attempt = 0; attempt < 2; attempt++) {
      final session = await _validSession(uid, epoch);
      _check(uid, epoch);
      if (!current()) throw _signIn;
      final response = await _client.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${session.token}',
        },
        body: jsonEncode(body),
      );
      _check(uid, epoch);
      if (!current()) throw _signIn;
      if (response.statusCode != 401) return response;
      if (identical(_session, session)) _session = null;
      if (attempt == 1) return response;
    }
    throw _signIn;
  }

  Future<void> logout() async {
    final session = _session;
    bind(null); // Block late responses even when the network is down.
    if (session == null || session.uid != _uid()) return;
    try {
      await _client
          .post(
            backendEndpoint('auth/logout'),
            headers: {'Authorization': 'Bearer ${session.token}'},
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      // Local sign-out still completes. A disconnected server cannot confirm
      // revocation; server-side expiration remains in force.
    }
  }
}
