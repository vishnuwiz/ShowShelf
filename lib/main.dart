import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:material_ui/material_ui.dart';

import 'account.dart';
import 'auth_service.dart';
import 'cloud_store.dart';
import 'firebase_auth_service.dart';
import 'firebase_options.dart';
import 'firestore_profile_store.dart';
import 'firestore_store.dart';
import 'list_store.dart';
import 'profile.dart';
import 'review_store.dart';
import 'screens/login.dart';
import 'screens/profile_setup.dart';
import 'shell.dart';
import 'state.dart';
import 'theme.dart';
import 'ui/kit.dart';
import 'ui/splash.dart';
import 'ui/web_frame.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  ReviewStore.instance = FirestoreReviewStore();
  ListStore.instance = FirestoreListStore();
  runApp(ShowShelfRoot(auth: FirebaseAuthService(), storeFor: FirestoreStore.new, profileFor: FirestoreProfileStore.new, splash: true));
}

/// Where a person's library is kept online.
typedef StoreFactory = CloudStore Function(String uid);

/// Where a person's profile is kept online.
typedef ProfileStoreFactory = ProfileStore Function(String uid);

/// Owns sign-in. Signed out it shows the login screen; signed in it loads that
/// person's profile (asking them to create one the first time), then builds their
/// library and keeps it saved to their own document.
class ShowShelfRoot extends StatefulWidget {
  const ShowShelfRoot({super.key, required this.auth, required this.storeFor, required this.profileFor, this.splash = false});
  final AuthService auth;
  final StoreFactory storeFor;
  final ProfileStoreFactory profileFor;
  final bool splash;

  @override
  State<ShowShelfRoot> createState() => _ShowShelfRootState();
}

class _ShowShelfRootState extends State<ShowShelfRoot> {
  // Stands in for the library while nobody is signed in (theme, scope).
  final _idle = AppState();
  AppState? _app;
  AppUser? _user;
  ProfileStore? _profiles;
  Profile? _profile;
  bool _profileLoading = false, _profileFailed = false;
  StreamSubscription<AppUser?>? _sub;

  @override
  void initState() {
    super.initState();
    _apply(widget.auth.current);
    _sub = widget.auth.changes().listen((u) => setState(() => _apply(u)));
  }

  /// A different person gets a different library. The same person (a guest
  /// who just made an account) keeps theirs.
  void _apply(AppUser? user) {
    final changed = user?.uid != _user?.uid;
    _user = user;
    if (!changed) return;
    final old = _app;
    _profile = null;
    if (user == null) {
      _app = null;
      _profiles = null;
    } else {
      _app = AppState(cloud: widget.storeFor(user.uid));
      unawaited(_app!.restore());
      _profiles = widget.profileFor(user.uid);
      unawaited(_loadProfile());
    }
    // After this frame, so nothing is still listening to it.
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  Future<void> _loadProfile() async {
    final store = _profiles;
    if (store == null) return;
    _profileLoading = true;
    _profileFailed = false;
    if (mounted) setState(() {});
    Profile? p;
    var failed = false;
    try {
      p = await store.load();
    } catch (e) {
      debugPrint('ShowShelf: could not load profile: $e');
      failed = true;
    }
    if (!mounted || store != _profiles) return; // signed out or switched meanwhile
    setState(() {
      _profile = p;
      _profileLoading = false;
      _profileFailed = failed;
    });
  }

  Future<void> _signOut() async {
    await _app?.flush();
    await widget.auth.signOut();
  }

  /// Removes the person's reviews, profile, username and library, then the account itself.
  /// Each step can be repeated, so a failed attempt can simply be tried again.
  Future<void> _deleteAccount({String? password}) async {
    final user = _user, app = _app;
    if (user == null || app == null) return;
    await widget.auth.reauthenticate(password: password);
    app.pauseSaving();
    try {
      await ReviewStore.instance.deleteAllBy(user.uid);
      await ListStore.instance.deleteAllBy(user.uid);
      await _profiles?.delete();
      await app.cloud?.delete();
      await widget.auth.deleteAccount();
    } catch (e) {
      app.resumeSaving();
      rethrow;
    }
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    _app?.dispose();
    _idle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ShowShelfApp(
    state: _app ?? _idle,
    splash: widget.splash,
    auth: widget.auth,
    user: _user,
    signOut: _signOut,
    deleteAccount: _deleteAccount,
    profile: _profile,
    profiles: _profiles,
    profileLoading: _profileLoading,
    profileFailed: _profileFailed,
    retryProfile: _loadProfile,
    setProfile: (p) => setState(() => _profile = p),
  );
}

class ShowShelfApp extends StatelessWidget {
  const ShowShelfApp({
    super.key,
    required this.state,
    this.splash = false,
    this.auth,
    this.user,
    this.signOut,
    this.deleteAccount,
    this.profile,
    this.profiles,
    this.profileLoading = false,
    this.profileFailed = false,
    this.retryProfile,
    this.setProfile,
  });
  final AppState state;

  /// Play the animated splash before the app (off in tests).
  final bool splash;

  /// Sign-in. Null runs the app without it, as widget tests do.
  final AuthService? auth;
  final AppUser? user;
  final Future<void> Function()? signOut;
  final Future<void> Function({String? password})? deleteAccount;
  final Profile? profile;
  final ProfileStore? profiles;
  final bool profileLoading, profileFailed;
  final VoidCallback? retryProfile;
  final ValueChanged<Profile>? setProfile;

  @override
  Widget build(BuildContext context) => AppScope(
    state: state,
    child: AccountScope(
      user: user,
      auth: auth,
      signOut: signOut,
      deleteAccount: deleteAccount,
      profile: profile,
      profiles: profiles,
      setProfile: setProfile,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => MaterialApp(
          title: 'ShowShelf',
          debugShowCheckedModeBanner: false,
          scrollBehavior: const _AppScrollBehavior(),
          theme: buildTheme(state.dark ? Ss.dark : Ss.light),
          themeAnimationDuration: const Duration(milliseconds: 300),
          builder: (context, child) => DefaultTextStyle(
            // Every screen, including ones opened above the shell, starts from the theme's font and text colour.
            style: TextStyle(fontFamily: 'Inter', fontSize: 15, color: Ss.of(context).text),
            child: child ?? const SizedBox.shrink(),
          ),
          home: _Gate(
            auth: auth,
            user: user,
            splash: splash,
            profile: profile,
            profiles: profiles,
            profileLoading: profileLoading,
            profileFailed: profileFailed,
            retryProfile: retryProfile,
            setProfile: setProfile,
          ),
        ),
      ),
    ),
  );
}

/// Login when signed out; once signed in, the profile (created the first time),
/// then the app. A short fade between each.
class _Gate extends StatelessWidget {
  const _Gate({
    required this.auth,
    required this.user,
    required this.splash,
    this.profile,
    this.profiles,
    this.profileLoading = false,
    this.profileFailed = false,
    this.retryProfile,
    this.setProfile,
  });
  final AuthService? auth;
  final AppUser? user;
  final bool splash;
  final Profile? profile;
  final ProfileStore? profiles;
  final bool profileLoading, profileFailed;
  final VoidCallback? retryProfile;
  final ValueChanged<Profile>? setProfile;

  @override
  Widget build(BuildContext context) {
    final a = auth;
    final u = user;
    final store = profiles;
    Widget page = a == null
        ? const Shell()
        : u == null
        ? WebFrame(key: const ValueKey('login'), child: LoginScreen(key: const ValueKey('login-screen'), auth: a))
        : profile != null
        ? Shell(key: ValueKey(u.uid))
        : profileLoading || store == null
        ? const WebFrame(key: ValueKey('profile-loading'), child: _ProfileLoading())
        : profileFailed
        ? WebFrame(key: const ValueKey('profile-failed'), child: _ProfileFailed(onRetry: retryProfile))
        : WebFrame(key: ValueKey('setup${u.uid}'), child: ProfileSetupScreen(store: store, onSaved: (p) => setProfile?.call(p)));
    if (a != null) page = AnimatedSwitcher(duration: ms(context, 350), child: page);
    return splash ? SplashGate(child: page) : page;
  }
}

/// Skeleton while the profile loads: avatar, name and a few cards.
class _ProfileLoading extends StatelessWidget {
  const _ProfileLoading();

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Semantics(
          label: 'Loading your profile',
          child: const Padding(
            padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Shimmer(width: 68, height: 68, radius: 16),
                    SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Shimmer(width: 160, height: 22, radius: 8),
                        SizedBox(height: 8),
                        Shimmer(width: 110, height: 14, radius: 6),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: 28),
                Shimmer(width: null, height: 220, radius: 24),
                SizedBox(height: 16),
                Shimmer(width: null, height: 90, radius: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The profile could not be read (usually offline). Offers a retry.
class _ProfileFailed extends StatelessWidget {
  const _ProfileFailed({this.onRetry});
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Ic(I.alert, size: 36, color: c.sub),
                const SizedBox(height: 14),
                Text("Couldn't load your profile", textAlign: TextAlign.center, style: ts(20, w: FontWeight.w700, ls: -.02)),
                const SizedBox(height: 6),
                Text('Check your connection and try again.', textAlign: TextAlign.center, style: ts(14, color: c.sub, height: 1.5)),
                const SizedBox(height: 20),
                SizedBox(width: 200, child: SsButton(label: 'Try again', onTap: () => onRetry?.call())),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lets a mouse or trackpad drag horizontal rails on the web, not only touch.
class _AppScrollBehavior extends ScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.stylus, PointerDeviceKind.trackpad};
}
