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
    this.votes = const {},
    this.spoiler = false,
    this.titleName = '',
  });

  final String titleId, uid, username, displayName, text;

  /// The title's name when it was written, so a feed can say what the review is about. Empty on older reviews.
  final String titleName;
  final int avatar;
  final int? rating; // 1 to 5 stars, when given
  final DateTime? createdAt, updatedAt;

  /// The author marked the text as giving away the story, so readers see it hidden until they choose to show it.
  final bool spoiler;

  /// Who reacted: voter uid to 1 (like) or -1 (dislike).
  final Map<String, int> votes;

  /// The id of this review's document, and what replies point at.
  String get id => '${titleId}_$uid';

  UserReview withVotes(Map<String, int> v) => UserReview(
    titleId: titleId,
    uid: uid,
    username: username,
    displayName: displayName,
    avatar: avatar,
    text: text,
    rating: rating,
    createdAt: createdAt,
    updatedAt: updatedAt,
    votes: v,
    spoiler: spoiler,
    titleName: titleName,
  );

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
    'spoiler': spoiler,
    'titleName': titleName,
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
      votes: parseVotes(j['votes']),
      spoiler: j['spoiler'] == true,
      titleName: j['titleName'] as String? ?? '',
    );
  }
}

/// Reads a stored `votes` map, keeping only likes (1) and dislikes (-1).
Map<String, int> parseVotes(Object? raw) {
  if (raw is! Map) return const {};
  final out = <String, int>{};
  raw.forEach((k, v) {
    if (k is String && (v == 1 || v == -1)) out[k] = v as int;
  });
  return out;
}

extension VoteCounts on Map<String, int> {
  int get likes => values.where((v) => v == 1).length;
  int get dislikes => values.where((v) => v == -1).length;
}

/// A reply to a ShowShelf review, stored at `replies/{id}`. [reviewId] is the review's document id.
class ReviewReply {
  const ReviewReply({
    this.id = '',
    required this.reviewId,
    required this.titleId,
    required this.uid,
    required this.username,
    required this.displayName,
    required this.avatar,
    required this.text,
    this.createdAt,
    this.votes = const {},
  });

  final String id, reviewId, titleId, uid, username, displayName, text;
  final int avatar;
  final DateTime? createdAt;
  final Map<String, int> votes;

  static const maxText = 1000;

  ReviewReply withVotes(Map<String, int> v) => ReviewReply(
    id: id,
    reviewId: reviewId,
    titleId: titleId,
    uid: uid,
    username: username,
    displayName: displayName,
    avatar: avatar,
    text: text,
    createdAt: createdAt,
    votes: v,
  );

  static String? textError(String v) {
    final t = v.trim();
    if (t.isEmpty) return 'Write something first.';
    if (t.length > maxText) return 'At most $maxText characters.';
    return null;
  }

  Map<String, dynamic> toJson() => {
    'reviewId': reviewId,
    'titleId': titleId,
    'uid': uid,
    'username': username,
    'displayName': displayName,
    'avatar': avatar,
    'text': text,
  };

  factory ReviewReply.fromJson(String id, Map<String, dynamic> j) => ReviewReply(
    id: id,
    reviewId: j['reviewId'] as String? ?? '',
    titleId: j['titleId'] as String? ?? '',
    uid: j['uid'] as String? ?? '',
    username: j['username'] as String? ?? '',
    displayName: j['displayName'] as String? ?? '',
    avatar: (j['avatar'] as num?)?.toInt() ?? 0,
    text: j['text'] as String? ?? '',
    createdAt: j['createdAt'] is Timestamp ? (j['createdAt'] as Timestamp).toDate() : null,
    votes: parseVotes(j['votes']),
  );
}

/// Something that happened to your review or reply: [kind] is 'reply' or 'like'. Stored at `activity/{id}`
/// and readable only by [to]. [targetType] and [targetId] say what was replied to or liked ('review' or 'reply').
class ActivityItem {
  const ActivityItem({
    this.id = '',
    required this.to,
    required this.from,
    required this.kind,
    required this.targetType,
    required this.targetId,
    required this.titleId,
    required this.titleName,
    required this.username,
    required this.displayName,
    required this.avatar,
    this.snippet = '',
    this.read = false,
    this.createdAt,
  });

  final String id, to, from, kind, targetType, targetId, titleId, titleName, username, displayName, snippet;
  final int avatar;
  final bool read;
  final DateTime? createdAt;

  /// Likes by the same person on the same thing are one item: this id never repeats.
  String get likeId => 'like_${targetType}_${targetId}_$from';

  Map<String, dynamic> toJson() => {
    'to': to,
    'from': from,
    'kind': kind,
    'targetType': targetType,
    'targetId': targetId,
    'titleId': titleId,
    'titleName': titleName,
    'username': username,
    'displayName': displayName,
    'avatar': avatar,
    'snippet': snippet,
    'read': false,
  };

  factory ActivityItem.fromJson(String id, Map<String, dynamic> j) => ActivityItem(
    id: id,
    to: j['to'] as String? ?? '',
    from: j['from'] as String? ?? '',
    kind: j['kind'] as String? ?? '',
    targetType: j['targetType'] as String? ?? '',
    targetId: j['targetId'] as String? ?? '',
    titleId: j['titleId'] as String? ?? '',
    titleName: j['titleName'] as String? ?? '',
    username: j['username'] as String? ?? '',
    displayName: j['displayName'] as String? ?? '',
    avatar: (j['avatar'] as num?)?.toInt() ?? 0,
    snippet: j['snippet'] as String? ?? '',
    read: j['read'] == true,
    createdAt: j['createdAt'] is Timestamp ? (j['createdAt'] as Timestamp).toDate() : null,
  );
}

/// One person following another. Stores a copy of the followed person's public name and picture,
/// taken from their reviews, so the Following list needs no profile read.
class Follow {
  const Follow({required this.follower, required this.followee, required this.username, required this.displayName, required this.avatar, this.createdAt});
  final String follower, followee, username, displayName;
  final int avatar;
  final DateTime? createdAt;

  String get id => '${follower}_$followee';

  Map<String, dynamic> toJson() => {'follower': follower, 'followee': followee, 'username': username, 'displayName': displayName, 'avatar': avatar};

  factory Follow.fromJson(Map<String, dynamic> j) => Follow(
    follower: j['follower'] as String? ?? '',
    followee: j['followee'] as String? ?? '',
    username: j['username'] as String? ?? '',
    displayName: j['displayName'] as String? ?? '',
    avatar: (j['avatar'] as num?)?.toInt() ?? 0,
    createdAt: j['createdAt'] is Timestamp ? (j['createdAt'] as Timestamp).toDate() : null,
  );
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

  /// Records [voter]'s reaction to [review]: 1 for like, -1 for dislike, 0 to take it back.
  Future<void> vote(UserReview review, String voter, int value);

  /// Every reply to any review of [titleId], oldest first.
  Future<List<ReviewReply>> repliesFor(String titleId);

  Future<void> addReply(ReviewReply reply);

  Future<void> deleteReply(String id);

  /// Records [voter]'s reaction to [reply]: 1 for like, -1 for dislike, 0 to take it back.
  Future<void> voteReply(ReviewReply reply, String voter, int value);

  /// Tells [item.to] about a reply or like. Best effort: a like by the same person on the same thing is only recorded once.
  Future<void> notify(ActivityItem item);

  /// The latest replies and likes on [uid]'s reviews and replies, newest first.
  Future<List<ActivityItem>> activityFor(String uid);

  /// Marks everything in [items] as seen.
  Future<void> markActivityRead(List<ActivityItem> items);

  /// Starts following [f.followee] as [f.follower].
  Future<void> follow(Follow f);

  Future<void> unfollow(String follower, String followee);

  /// Everyone [uid] follows, newest first.
  Future<List<Follow>> following(String uid);

  /// The latest reviews written by any of [uids], newest first, at most [limit].
  Future<List<UserReview>> reviewsBy(List<String> uids, {int limit = 50});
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
  @override
  Future<void> vote(UserReview review, String voter, int value) async {}
  @override
  Future<List<ReviewReply>> repliesFor(String titleId) async => const [];
  @override
  Future<void> addReply(ReviewReply reply) async {}
  @override
  Future<void> deleteReply(String id) async {}
  @override
  Future<void> voteReply(ReviewReply reply, String voter, int value) async {}
  @override
  Future<void> notify(ActivityItem item) async {}
  @override
  Future<List<ActivityItem>> activityFor(String uid) async => const [];
  @override
  Future<void> markActivityRead(List<ActivityItem> items) async {}
  @override
  Future<void> follow(Follow f) async {}
  @override
  Future<void> unfollow(String follower, String followee) async {}
  @override
  Future<List<Follow>> following(String uid) async => const [];
  @override
  Future<List<UserReview>> reviewsBy(List<String> uids, {int limit = 50}) async => const [];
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

  CollectionReference<Map<String, dynamic>> get _replies => _db.collection('replies');

  /// Deletes every document in [docs], 400 to a batch.
  Future<void> _deleteAll(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) async {
    for (var i = 0; i < docs.length; i += 400) {
      final batch = _db.batch();
      for (final d in docs.skip(i).take(400)) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }

  @override
  Future<void> delete(String titleId, String uid) async {
    final id = '${titleId}_$uid';
    // Replies go with the review. The review's author is allowed to remove them.
    await _deleteAll((await _replies.where('reviewId', isEqualTo: id).get()).docs);
    await _col.doc(id).delete();
  }

  @override
  Future<void> deleteAllBy(String uid) async {
    final mine = await _col.where('uid', isEqualTo: uid).get();
    for (final d in mine.docs) {
      await _deleteAll((await _replies.where('reviewId', isEqualTo: d.id).get()).docs);
    }
    await _deleteAll(mine.docs);
    await _deleteAll((await _replies.where('uid', isEqualTo: uid).get()).docs);
    await _deleteAll((await _activity.where('to', isEqualTo: uid).get()).docs);
    await _deleteAll((await _follows.where('follower', isEqualTo: uid).get()).docs);
  }

  CollectionReference<Map<String, dynamic>> get _follows => _db.collection('follows');

  @override
  Future<void> follow(Follow f) => _follows.doc(f.id).set({...f.toJson(), 'createdAt': FieldValue.serverTimestamp()});

  @override
  Future<void> unfollow(String follower, String followee) => _follows.doc('${follower}_$followee').delete();

  @override
  Future<List<Follow>> following(String uid) async {
    final snap = await _follows.where('follower', isEqualTo: uid).limit(200).get();
    final out = [for (final d in snap.docs) Follow.fromJson(d.data())];
    out.sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));
    return out;
  }

  @override
  Future<List<UserReview>> reviewsBy(List<String> uids, {int limit = 50}) async {
    final out = <UserReview>[];
    // `whereIn` takes ten values at a time. No ordering in the query, so no composite index is needed.
    for (var i = 0; i < uids.length; i += 10) {
      final snap = await _col.where('uid', whereIn: uids.sublist(i, i + 10 > uids.length ? uids.length : i + 10)).limit(200).get();
      out.addAll([for (final d in snap.docs) UserReview.fromJson(d.data())]);
    }
    out.sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    return out.take(limit).toList();
  }

  CollectionReference<Map<String, dynamic>> get _activity => _db.collection('activity');

  @override
  Future<void> vote(UserReview review, String voter, int value) =>
      _col.doc(review.id).update({'votes.$voter': value == 0 ? FieldValue.delete() : value});

  @override
  Future<List<ReviewReply>> repliesFor(String titleId) async {
    final snap = await _replies.where('titleId', isEqualTo: titleId).limit(500).get();
    final out = [for (final d in snap.docs) ReviewReply.fromJson(d.id, d.data())];
    out.sort((a, b) => (a.createdAt ?? DateTime.now()).compareTo(b.createdAt ?? DateTime.now()));
    return out;
  }

  @override
  Future<void> addReply(ReviewReply r) => _replies.add({...r.toJson(), 'createdAt': FieldValue.serverTimestamp()});

  @override
  Future<void> deleteReply(String id) => _replies.doc(id).delete();

  @override
  Future<void> voteReply(ReviewReply reply, String voter, int value) =>
      _replies.doc(reply.id).update({'votes.$voter': value == 0 ? FieldValue.delete() : value});

  @override
  Future<void> notify(ActivityItem item) async {
    final data = {...item.toJson(), 'createdAt': FieldValue.serverTimestamp()};
    if (item.kind == 'like') {
      await _activity.doc(item.likeId).set(data); // a second like is refused by the rules, which is the point
    } else {
      await _activity.add(data);
    }
  }

  @override
  Future<List<ActivityItem>> activityFor(String uid) async {
    final snap = await _activity.where('to', isEqualTo: uid).limit(100).get();
    final out = [for (final d in snap.docs) ActivityItem.fromJson(d.id, d.data())];
    out.sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));
    return out;
  }

  @override
  Future<void> markActivityRead(List<ActivityItem> items) async {
    final unread = [for (final i in items) if (!i.read) i.id];
    for (var i = 0; i < unread.length; i += 400) {
      final batch = _db.batch();
      for (final id in unread.skip(i).take(400)) {
        batch.update(_activity.doc(id), {'read': true});
      }
      await batch.commit();
    }
  }
}
