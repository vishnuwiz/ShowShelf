/// Where one user's data lives online.
///
/// One document per person, `users/{uid}`. It holds the library (status,
/// ratings, watched episodes, saved titles) and the profile, so opening the app
/// costs one read.
abstract class CloudStore {
  /// The saved document, or null when this user has nothing saved yet.
  Future<Map<String, dynamic>?> load();

  /// Replaces the library fields of the saved document. Leaves the profile alone.
  Future<void> save(Map<String, dynamic> data);

  /// Replaces the profile. Leaves the library alone.
  Future<void> saveProfile(Map<String, dynamic> profile);
}
