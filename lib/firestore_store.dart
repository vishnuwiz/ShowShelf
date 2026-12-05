import 'package:cloud_firestore/cloud_firestore.dart';

import 'cloud_store.dart';

/// Firestore implementation of [CloudStore], keyed by the signed-in user's uid.
class FirestoreStore implements CloudStore {
  FirestoreStore(this.uid);

  final String uid;

  DocumentReference<Map<String, dynamic>> get _doc => FirebaseFirestore.instance.collection('users').doc(uid);

  @override
  Future<Map<String, dynamic>?> load() async => (await _doc.get()).data();

  // mergeFields replaces each listed field whole (a removed status really goes away)
  // and leaves every other field, such as the profile, untouched.
  @override
  Future<void> save(Map<String, dynamic> data) => _doc.set(
    {...data, 'updatedAt': FieldValue.serverTimestamp()},
    SetOptions(mergeFields: [...data.keys, 'updatedAt']),
  );

  @override
  Future<void> saveProfile(Map<String, dynamic> profile) => _doc.set(
    {'profile': profile, 'updatedAt': FieldValue.serverTimestamp()},
    SetOptions(mergeFields: ['profile', 'updatedAt']),
  );
}
