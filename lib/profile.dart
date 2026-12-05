/// A person's public profile: who they are inside ShowShelf.
/// Stored in their own Firestore document, `users/{uid}`, under `profile`.
class UserProfile {
  const UserProfile({required this.username, required this.displayName, required this.avatar, required this.created});

  /// Lowercase handle, 3 to 20 characters: a-z, 0-9, dot and underscore.
  final String username;
  final String displayName;

  /// Index into the avatar set (see ui/avatars.dart).
  final int avatar;
  final DateTime created;

  UserProfile copyWith({String? username, String? displayName, int? avatar}) =>
      UserProfile(username: username ?? this.username, displayName: displayName ?? this.displayName, avatar: avatar ?? this.avatar, created: created);

  Map<String, dynamic> toJson() => {
    'username': username,
    'displayName': displayName,
    'avatar': avatar,
    'created': created.toUtc().toIso8601String(),
  };

  /// Null when [o] is missing or not a complete profile.
  static UserProfile? tryParse(Object? o) {
    if (o is! Map) return null;
    final u = o['username'], n = o['displayName'];
    if (u is! String || n is! String || u.isEmpty || n.isEmpty) return null;
    final a = o['avatar'];
    return UserProfile(
      username: u,
      displayName: n,
      avatar: a is num ? a.toInt() : 0,
      created: DateTime.tryParse('${o['created']}')?.toLocal() ?? DateTime.now(),
    );
  }

  @override
  bool operator ==(Object other) => other is UserProfile && other.username == username && other.displayName == displayName && other.avatar == avatar;

  @override
  int get hashCode => Object.hash(username, displayName, avatar);
}

final _usernameRe = RegExp(r'^[a-z0-9._]{3,20}$');

/// An error message for [v], or null when it is fine.
String? usernameError(String v) {
  final s = v.trim();
  if (s.isEmpty) return 'Choose a username.';
  if (s.length < 3) return 'Use at least 3 characters.';
  if (s.length > 20) return 'Use 20 characters or fewer.';
  if (!_usernameRe.hasMatch(s)) return 'Use lowercase letters, numbers, dots and underscores.';
  return null;
}

String? displayNameError(String v) {
  final s = v.trim();
  if (s.isEmpty) return 'Enter a display name.';
  if (s.length > 30) return 'Use 30 characters or fewer.';
  return null;
}
