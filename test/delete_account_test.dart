import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showshelf/auth_service.dart';
import 'package:showshelf/cloud_store.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/haptics.dart';
import 'package:showshelf/main.dart';
import 'package:showshelf/review_store.dart';
import 'package:showshelf/screens/login.dart';
import 'package:showshelf/tmdb.dart';
import 'package:showshelf/ui/kit.dart';

import 'fakes.dart';

class _Cloud implements CloudStore {
  bool deleted = false;
  int saves = 0;

  @override
  Future<Map<String, dynamic>?> load() async => null;

  @override
  Future<void> save(Map<String, dynamic> data) async => saves++;

  @override
  Future<void> delete() async => deleted = true;
}

UserReview review(String uid) => UserReview(titleId: 'm100', uid: uid, username: 'x_$uid', displayName: 'X', avatar: 1, text: 'Good.');

late FakeAuth auth;
late FakeProfiles profiles;
late _Cloud cloud;
late FakeReviewStore reviews;

/// Signed in with an email account, on Settings with the Delete account row on screen.
Future<void> openDelete(WidgetTester tester, {AppUser? user}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  remoteShows.clear();
  addTearDown(remoteShows.clear);
  final before = Tmdb.instance;
  Tmdb.instance = fakeTmdb();
  addTearDown(() => Tmdb.instance = before);
  final reviewsBefore = ReviewStore.instance;
  reviews = FakeReviewStore([review('u1'), review('someone-else')]);
  ReviewStore.instance = reviews;
  addTearDown(() => ReviewStore.instance = reviewsBefore);

  auth = FakeAuth(user ?? const AppUser(uid: 'u1', email: 'tess@example.com', hasPassword: true));
  profiles = FakeProfiles.ready();
  cloud = _Cloud();
  await tester.pumpWidget(ShowShelfRoot(auth: auth, storeFor: (_) => cloud, profileFor: (_) => profiles));
  await tester.pumpAndSettle();

  await tester.tap(find.text('Profile').last);
  await tester.pumpAndSettle();
  final scroller = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
  await tester.scrollUntilVisible(find.text('All settings'), 300, scrollable: scroller);
  await tester.ensureVisible(find.text('All settings'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('All settings'));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text('Delete account'), 300, scrollable: scroller);
  await tester.ensureVisible(find.text('Delete account'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => Haptics.enabled = false);
  tearDownAll(() => Haptics.enabled = true);

  testWidgets('deleting asks for the password, then removes everything and returns to sign-in', (tester) async {
    await openDelete(tester);
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    expect(find.text('Delete your account?'), findsOneWidget);

    await tester.tap(find.text('Delete forever'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your password to confirm.'), findsOneWidget);
    expect(auth.calls, isNot(contains('deleteAccount')));

    await tester.enterText(find.byType(TextField), 'secret1');
    await tester.tap(find.text('Delete forever'));
    await tester.pumpAndSettle();

    expect(auth.calls, containsAllInOrder(['reauth secret1', 'deleteAccount']));
    expect(profiles.deleted, isTrue);
    expect(cloud.deleted, isTrue);
    expect(reviews.items.map((r) => r.uid), ['someone-else']);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Delete your account?'), findsNothing);
  });

  testWidgets('a wrong password keeps the account and shows the message', (tester) async {
    await openDelete(tester);
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    auth.failNext = const AuthFailure('Email or password is wrong. Check both, or reset your password.', field: AuthField.password);
    await tester.enterText(find.byType(TextField), 'nope');
    await tester.tap(find.text('Delete forever'));
    await tester.pumpAndSettle();

    expect(find.text('Email or password is wrong. Check both, or reset your password.'), findsOneWidget);
    expect(find.text('Delete your account?'), findsOneWidget);
    expect(auth.calls, isNot(contains('deleteAccount')));
    expect(cloud.deleted, isFalse);
    expect(profiles.deleted, isFalse);
    expect(reviews.items, hasLength(2));
  });

  testWidgets('cancel leaves everything as it was', (tester) async {
    await openDelete(tester);
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Delete your account?'), findsNothing);
    expect(auth.calls, isNot(contains('deleteAccount')));
  });

  testWidgets('a guest is not asked for a password', (tester) async {
    await openDelete(tester, user: const AppUser(uid: 'g1', isGuest: true));
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('Delete forever'));
    await tester.pumpAndSettle();
    expect(auth.calls, containsAllInOrder(['reauth null', 'deleteAccount']));
    expect(cloud.deleted, isTrue);
    expect(find.byType(LoginScreen), findsOneWidget);
  });
}
