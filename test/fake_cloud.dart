import 'package:showshelf/cloud_store.dart';

/// An in-memory stand-in for the Firestore document of one person.
class FakeCloud implements CloudStore {
  FakeCloud([this.doc]);

  Map<String, dynamic>? doc;
  int saves = 0;

  Map<String, dynamic>? get profile => doc?['profile'] as Map<String, dynamic>?;

  @override
  Future<Map<String, dynamic>?> load() async => doc;

  @override
  Future<void> save(Map<String, dynamic> data) async {
    doc = {...?doc, ...data};
    saves++;
  }

  @override
  Future<void> saveProfile(Map<String, dynamic> p) async {
    doc = {...?doc, 'profile': p};
  }
}

/// A cloud that cannot be reached.
class OfflineCloud implements CloudStore {
  @override
  Future<Map<String, dynamic>?> load() async => throw Exception('offline');

  @override
  Future<void> save(Map<String, dynamic> data) async => throw Exception('offline');

  @override
  Future<void> saveProfile(Map<String, dynamic> profile) async => throw Exception('offline');
}

/// A saved profile, for tests that start with someone already set up.
Map<String, dynamic> savedProfile({String name = 'Maya', String user = 'maya', int avatar = 1}) => {
  'username': user,
  'displayName': name,
  'avatar': avatar,
  'created': '2026-01-05T10:00:00.000Z',
};
