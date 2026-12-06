/// The signed-in person's public profile, stored at `profiles/{uid}`.
class Profile {
  const Profile({required this.username, required this.displayName, required this.avatar, this.joined});

  /// Unique handle, lowercase: letters, numbers and underscores.
  final String username;
  final String displayName;

  /// Index into the avatar set (see ui/avatars.dart).
  final int avatar;

  /// When the profile was first saved; null until the server has stamped it.
  final DateTime? joined;

  Map<String, dynamic> toJson() => {'username': username, 'displayName': displayName, 'avatar': avatar};

  factory Profile.fromJson(Map<String, dynamic> j) {
    return Profile(
      username: j['username'] as String? ?? '',
      displayName: j['displayName'] as String? ?? '',
      avatar: (j['avatar'] as num?)?.toInt() ?? 0,
      joined: j['joined'] is DateTime ? j['joined'] as DateTime : null,
    );
  }
}

/// Someone else already has this username.
class UsernameTaken implements Exception {
  const UsernameTaken();
}

/// Where one person's profile lives. [FirestoreProfileStore] is the real one; tests use a fake.
abstract class ProfileStore {
  /// The saved profile, or null when this person has not created one yet.
  Future<Profile?> load();

  /// Saves [profile] and claims its username, releasing [previous] if it changed.
  /// Throws [UsernameTaken] when the username belongs to someone else.
  Future<void> save(Profile profile, {String? previous});

  /// Removes the profile and the username it claimed, so the name can be used again.
  Future<void> delete();
}

/// Usernames are 3 to 20 lowercase letters, numbers or underscores.
final usernamePattern = RegExp(r'^[a-z0-9_]{3,20}$');

/// What is wrong with [v] as a username, or null when it is fine.
String? usernameError(String v) {
  if (v.length < 3) return 'At least 3 characters.';
  if (v.length > 20) return 'At most 20 characters.';
  if (!usernamePattern.hasMatch(v)) return 'Use letters, numbers and underscores only.';
  return null;
}

/// What is wrong with [v] as a display name, or null when it is fine.
String? displayNameError(String v) {
  if (v.isEmpty) return 'Enter a name.';
  if (v.length > 30) return 'At most 30 characters.';
  return null;
}
