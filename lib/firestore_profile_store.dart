import 'package:cloud_firestore/cloud_firestore.dart';

import 'profile.dart';

/// Firestore implementation of [ProfileStore].
///
/// The profile is `profiles/{uid}`. Each username is claimed by a `usernames/{username}`
/// document holding the owner's uid, written in the same transaction, so two people can
/// never end up with the same username.
class FirestoreProfileStore implements ProfileStore {
  FirestoreProfileStore(this.uid);

  final String uid;

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  DocumentReference<Map<String, dynamic>> get _doc => _db.collection('profiles').doc(uid);

  @override
  Future<Profile?> load() async {
    final d = (await _doc.get()).data();
    if (d == null) return null;
    final joined = d['joined'];
    return Profile.fromJson({...d, 'joined': joined is Timestamp ? joined.toDate() : null});
  }

  @override
  Future<void> save(Profile profile, {String? previous}) => _db.runTransaction((tx) async {
    final claim = _db.collection('usernames').doc(profile.username);
    final owner = (await tx.get(claim)).data()?['uid'];
    if (owner != null && owner != uid) throw const UsernameTaken();
    final existing = await tx.get(_doc);
    if (owner == null) tx.set(claim, {'uid': uid});
    if (previous != null && previous != profile.username) tx.delete(_db.collection('usernames').doc(previous));
    tx.set(_doc, {
      ...profile.toJson(),
      'joined': existing.data()?['joined'] ?? FieldValue.serverTimestamp(),
    });
  });

  @override
  Future<void> delete() async {
    final username = (await _doc.get()).data()?['username'];
    final batch = _db.batch()..delete(_doc);
    if (username is String && username.isNotEmpty) batch.delete(_db.collection('usernames').doc(username));
    await batch.commit();
  }
}
