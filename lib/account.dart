import 'package:material_ui/material_ui.dart';

import 'auth_service.dart';
import 'profile.dart';

/// Who is signed in and how to sign out, for screens below the app root.
/// Empty (all null) when the app runs without sign-in, as in widget tests.
class AccountScope extends InheritedWidget {
  const AccountScope({super.key, this.user, this.auth, this.signOut, this.deleteAccount, this.profile, this.profiles, this.setProfile, required super.child});

  final AppUser? user;
  final AuthService? auth;

  /// The signed-in person's profile, and where it is saved. Null without sign-in.
  final Profile? profile;
  final ProfileStore? profiles;

  /// Replaces the profile on screen after an edit has been saved.
  final ValueChanged<Profile>? setProfile;

  /// Saves the library, then signs out.
  final Future<void> Function()? signOut;

  /// Deletes the account and everything saved for it, then signs out. [password] is for email accounts.
  /// Throws [AuthFailure].
  final Future<void> Function({String? password})? deleteAccount;

  static AccountScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AccountScope>();

  @override
  bool updateShouldNotify(AccountScope old) => user != old.user || auth != old.auth || profile != old.profile || profiles != old.profiles;
}
