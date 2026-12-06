import 'dart:async';

/// The signed-in person, as the screens need to see them.
class AppUser {
  const AppUser({required this.uid, this.email, this.isGuest = false, this.hasPassword = false});

  final String uid;
  final String? email;

  /// Signed in without an account. Their shelf is kept online, but only this
  /// sign-in can reach it until they create an account.
  final bool isGuest;

  /// Signs in with an email and password, so deleting the account needs the password again.
  final bool hasPassword;

  @override
  bool operator ==(Object other) => other is AppUser && other.uid == uid && other.email == email && other.isGuest == isGuest && other.hasPassword == hasPassword;

  @override
  int get hashCode => Object.hash(uid, email, isGuest, hasPassword);
}

/// Which field a failure belongs next to.
enum AuthField { email, password }

/// A sign-in problem with a message that can be shown as written.
class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.field, this.cancelled = false});

  /// The person closed the Google window. Nothing to show.
  const AuthFailure.cancelled() : this('', cancelled: true);

  final String message;
  final AuthField? field;
  final bool cancelled;

  @override
  String toString() => 'AuthFailure($message)';
}

/// What the app needs from sign-in. [FirebaseAuthService] is the real one;
/// tests use a fake.
abstract class AuthService {
  /// Who is signed in right now, or null.
  AppUser? get current;

  /// Emits whenever the person signs in, signs out or their account changes.
  Stream<AppUser?> changes();

  /// Throws [AuthFailure].
  Future<void> signIn(String email, String password);

  /// Creates an account. A guest keeps their shelf: the account is attached
  /// to the guest sign-in instead of starting a new one. Throws [AuthFailure].
  Future<void> register(String email, String password);

  /// Emails a reset link. Throws [AuthFailure].
  Future<void> sendReset(String email);

  /// Google account sign-in. A guest keeps their shelf: Google is attached to
  /// the guest sign-in. Throws [AuthFailure].
  Future<void> signInWithGoogle();

  /// Throws [AuthFailure].
  Future<void> continueAsGuest();

  Future<void> signOut();

  /// Proves it is really the account owner, which Firebase asks for before deleting an account.
  /// Uses [password] for email accounts and the Google window for Google accounts. A guest has
  /// nothing to prove. Throws [AuthFailure].
  Future<void> reauthenticate({String? password});

  /// Deletes the signed-in account for good. Throws [AuthFailure].
  Future<void> deleteAccount();
}
