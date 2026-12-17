import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

String _text(Object? value) => value is String ? value.trim() : '';

class SurveyQuestion {
  const SurveyQuestion(this.id, this.text, {required this.active});
  final String id, text;
  final bool active;

  bool get available => active && text.trim().isNotEmpty;

  static String? validate(String? text) {
    final value = text?.trim() ?? '';
    if (value.isEmpty) return 'Enter a question.';
    if (value.length > 240) return 'Use 240 characters or fewer.';
    return null;
  }
}

class SurveyReply {
  const SurveyReply({
    required this.questionId,
    required this.role,
    required this.comment,
    required this.rating,
    required this.name,
    this.createdAt,
  });
  final String questionId, role, name, comment;
  final int? rating;
  final DateTime? createdAt;

  factory SurveyReply.fromData(Map<String, dynamic> data) {
    final timestamp = data['createdAt'];
    final stars = data['rating'];
    return SurveyReply(
      questionId: _text(data['questionId']),
      role: _text(data['userRole']),
      name: _text(data['userName']),
      comment: _text(data['answer']),
      rating: stars is int && stars >= 1 && stars <= 5 ? stars : null,
      createdAt: timestamp is Timestamp ? timestamp.toDate().toLocal() : null,
    );
  }

  static String? validate(int rating, String comment) {
    if (rating < 1 || rating > 5) return 'Choose a rating from 1 to 5.';
    if (comment.trim().isEmpty) return 'Add a comment before sending.';
    if (comment.trim().length > 1000) return 'Use 1,000 characters or fewer.';
    return null;
  }
}

class QuestionUnavailable implements Exception {
  const QuestionUnavailable();
}

abstract interface class FeedbackStore {
  String? get currentUid;
  Stream<List<SurveyQuestion>> questions({required bool activeOnly});
  Future<void> submit({
    required String uid,
    required String role,
    required SurveyQuestion question,
    required int rating,
    required String comment,
  });
  Future<void> addQuestion(String text);
  Future<void> setActive(String id, bool active);
  Stream<List<SurveyReply>> replies(String questionId, {required int limit});
}

class FirebaseFeedbackStore implements FeedbackStore {
  const FirebaseFeedbackStore();

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _questions =>
      _db.collection('feedback_questions');
  CollectionReference<Map<String, dynamic>> get _answers =>
      _db.collection('feedback_answers');

  @override
  String? get currentUid => FirebaseAuth.instance.currentUser?.uid;

  @override
  Stream<List<SurveyQuestion>> questions({required bool activeOnly}) {
    Query<Map<String, dynamic>> query = _questions;
    if (activeOnly) query = query.where('isActive', isEqualTo: true);
    return query.snapshots().map((snapshot) {
      final result = snapshot.docs
          .map((doc) {
            final data = doc.data();
            return SurveyQuestion(
              doc.id,
              _text(data['question']),
              active: data['isActive'] == true,
            );
          })
          .where((item) => !activeOnly || item.available)
          .toList();
      result.sort(
        (a, b) => a.text.toLowerCase().compareTo(b.text.toLowerCase()),
      );
      return result;
    });
  }

  @override
  Future<void> submit({
    required String uid,
    required String role,
    required SurveyQuestion question,
    required int rating,
    required String comment,
  }) async {
    if (uid != currentUid ||
        !const {'artist', 'tourist'}.contains(role) ||
        SurveyReply.validate(rating, comment) != null) {
      throw StateError('Invalid feedback');
    }
    if (!question.available) throw const QuestionUnavailable();
    final newAnswer = _answers.doc();
    await _db.runTransaction((transaction) async {
      // Recheck the author and question at write time; stale screens cannot
      // silently submit answers to a disabled or reworded question.
      final profile = (await transaction.get(
        _db.collection('users').doc(uid),
      )).data();
      final active = (await transaction.get(
        _questions.doc(question.id),
      )).data();
      if (profile?['role'] != role || currentUid != uid) {
        throw StateError('Session changed');
      }
      if (active?['isActive'] != true ||
          _text(active?['question']) != question.text) {
        throw const QuestionUnavailable();
      }
      final name = _text(profile?['name']);
      transaction.set(newAnswer, {
        'questionId': question.id,
        'userId': uid,
        'userRole': role,
        'userName': name.isEmpty ? 'Member' : name,
        'rating': rating,
        'answer': comment.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Future<void> addQuestion(String text) async {
    if (SurveyQuestion.validate(text) != null) {
      throw ArgumentError('Invalid question');
    }
    await _questions.add({
      'question': text.trim(),
      'isActive': true,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> setActive(String id, bool active) =>
      _questions.doc(id).update({'isActive': active});

  @override
  Stream<List<SurveyReply>> replies(String questionId, {required int limit}) {
    // Page by the built-in ID order rather than requiring a composite index.
    return _answers
        .where('questionId', isEqualTo: questionId)
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) => [
            for (final doc in snapshot.docs) SurveyReply.fromData(doc.data()),
          ],
        );
  }
}
