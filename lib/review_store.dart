import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

/// A review written in ShowShelf, stored at `reviews/{titleId}_{uid}`: one per person per title.
/// The name and avatar are copied in when it is written, as profiles themselves are private.
class UserReview {
  const UserReview({
    required this.titleId,
    required this.uid,
    required this.username,
    required this.displayName,
    required this.avatar,
    required this.text,
    this.rating,
    this.createdAt,
    this.updatedAt,
  });

  final String titleId, uid, username, displayName, text;
  final int avatar;
  final int? rating; // 1 to 5 stars, when given
  final DateTime? createdAt, updatedAt;

  static const maxText = 2000;

  /// What is wrong with [v] as review text, or null when it is fine.
  static String? textError(String v) {
    final t = v.trim();
    if (t.isEmpty) return 'Write something first.';
    if (t.length > maxText) return 'At most $maxText characters.';
    return null;
  }

  Map<String, dynamic> toJson() => {
    'titleId': titleId,
    'uid': uid,
    'username': username,
    'displayName': displayName,
    'avatar': avatar,
    'rating': rating,
    'text': text,
  };

  factory UserReview.fromJson(Map<String, dynamic> j) {
    DateTime? when(Object? v) => v is Timestamp ? v.toDate() : (v is DateTime ? v : null);
    return UserReview(
      titleId: j['titleId'] as String? ?? '',
      uid: j['uid'] as String? ?? '',
      username: j['username'] as String? ?? '',
      displayName: j['displayName'] as String? ?? '',
      avatar: (j['avatar'] as num?)?.toInt() ?? 0,
      rating: (j['rating'] as num?)?.toInt(),
      text: j['text'] as String? ?? '',
      createdAt: when(j['createdAt']),
      updatedAt: when(j['updatedAt']),
    );
  }
}

/// Where ShowShelf reviews are kept. [FirestoreReviewStore] is the real one.
/// The default does nothing and says it is unavailable, so the section is hidden until
/// the app root installs a real store (and tests install a fake).
abstract class ReviewStore {
  static ReviewStore instance = const NoReviewStore();

  bool get available;

  /// Everyone's reviews of [titleId], newest first.
  Future<List<UserReview>> list(String titleId);

  /// Writes the signed-in person's review, replacing their earlier one for the same title.
  Future<void> save(UserReview review);

  Future<void> delete(String titleId, String uid);

  /// Removes every review written by [uid], as part of deleting the account.
  Future<void> deleteAllBy(String uid);
}

class NoReviewStore implements ReviewStore {
  const NoReviewStore();
  @override
  bool get available => false;
  @override
  Future<List<UserReview>> list(String titleId) async => const [];
  @override
  Future<void> save(UserReview review) async {}
  @override
  Future<void> delete(String titleId, String uid) async {}
  @override
  Future<void> deleteAllBy(String uid) async {}
}

class FirestoreReviewStore implements ReviewStore {
  FirebaseFirestore get _db => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _col => _db.collection('reviews');

  @override
  bool get available => true;

  @override
  Future<List<UserReview>> list(String titleId) async {
    final QuerySnapshot<Map<String, dynamic>> snap;
    try {
      snap = await _col.where('titleId', isEqualTo: titleId).limit(100).get();
    } catch (e) {
      debugPrint('ShowShelf reviews: could not load $titleId: $e');
      rethrow;
    }
    final out = [for (final d in snap.docs) UserReview.fromJson(d.data())];
    out.sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));
    return out;
  }

  @override
  Future<void> save(UserReview r) async {
    final ref = _col.doc('${r.titleId}_${r.uid}');
    final existing = await ref.get();
    if (existing.exists) {
      await ref.update({...r.toJson(), 'updatedAt': FieldValue.serverTimestamp()});
    } else {
      await ref.set({...r.toJson(), 'createdAt': FieldValue.serverTimestamp(), 'updatedAt': FieldValue.serverTimestamp()});
    }
  }

  @override
  Future<void> delete(String titleId, String uid) => _col.doc('${titleId}_$uid').delete();

  @override
  Future<void> deleteAllBy(String uid) async {
    final snap = await _col.where('uid', isEqualTo: uid).get();
    for (var i = 0; i < snap.docs.length; i += 400) {
      final batch = _db.batch();
      for (final d in snap.docs.skip(i).take(400)) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }
}
