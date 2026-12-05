import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showshelf/auth_service.dart';
import 'package:showshelf/cloud_store.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/main.dart';
import 'package:showshelf/profile.dart';
import 'package:showshelf/screens/profile_setup.dart';
import 'package:showshelf/shell.dart';
import 'package:showshelf/ui/avatars.dart';
import 'package:showshelf/ui/kit.dart';

import 'auth_test.dart' show FakeAuth;
import 'fake_cloud.dart';

Finder button(String label) => find.widgetWithText(SsButton, label);

Future<void> open(WidgetTester tester, FakeAuth auth, CloudStore Function(String) storeFor) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ShowShelfRoot(auth: auth, storeFor: storeFor));
  await tester.pumpAndSettle();
}

void main() {
  setUp(remoteShows.clear);

  group('username and display name rules', () {
    test('usernames', () {
      expect(usernameError(''), 'Choose a username.');
      expect(usernameError('ab'), 'Use at least 3 characters.');
      expect(usernameError('a' * 21), 'Use 20 characters or fewer.');
      expect(usernameError('Has Space'), isNotNull);
      expect(usernameError('maya.rao_9'), isNull);
    });
    test('display names', () {
      expect(displayNameError('  '), 'Enter a display name.');
      expect(displayNameError('Maya Rao'), isNull);
    });
    test('a saved profile parses back, and junk does not', () {
      final p = UserProfile.tryParse(savedProfile(name: 'Maya', user: 'maya', avatar: 5))!;
      expect((p.displayName, p.username, p.avatar), ('Maya', 'maya', 5));
      expect(UserProfile.tryParse(null), isNull);
      expect(UserProfile.tryParse({'username': 'x'}), isNull);
    });
  });

  testWidgets('there are twelve pictures to choose from', (tester) async {
    final auth = FakeAuth(const AppUser(uid: 'u1', email: 'a@b.co'));
    await open(tester, auth, (_) => FakeCloud());
    expect(find.byType(ProfileAvatar), findsNWidgets(avatarCount + 1)); // the grid and the large preview
  });

  testWidgets('a new person is asked for a profile, then enters the app', (tester) async {
    final auth = FakeAuth(const AppUser(uid: 'u1', email: 'a@b.co'));
    final cloud = FakeCloud();
    await open(tester, auth, (_) => cloud);
    expect(find.byType(ProfileSetupScreen), findsOneWidget);
    expect(find.text('Create your profile'), findsOneWidget);
    expect(find.byType(Shell), findsNothing);

    await tester.ensureVisible(button('Create profile'));
    await tester.tap(button('Create profile'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a display name.'), findsOneWidget);
    expect(find.text('Choose a username.'), findsOneWidget);
    expect(cloud.profile, isNull);

    await tester.tap(find.bySemanticsLabel('Picture 3'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Maya Rao');
    await tester.enterText(find.byType(TextField).at(1), 'Maya_W');
    await tester.ensureVisible(button('Create profile'));
    await tester.tap(button('Create profile'));
    await tester.pumpAndSettle();

    expect(find.byType(Shell), findsOneWidget);
    expect(cloud.profile!['username'], 'maya_w'); // lowercased as typed
    expect(cloud.profile!['displayName'], 'Maya Rao');
    expect(cloud.profile!['avatar'], 2);
    expect(find.text('Welcome back, Maya Rao'), findsOneWidget);
  });

  testWidgets('someone with a saved profile goes straight to the app', (tester) async {
    final auth = FakeAuth(const AppUser(uid: 'u1', email: 'a@b.co'));
    await open(tester, auth, (_) => FakeCloud({'profile': savedProfile()}));
    expect(find.byType(ProfileSetupScreen), findsNothing);
    expect(find.text('Welcome back, Maya'), findsOneWidget);
  });

  testWidgets('the profile is read from the signed-in person\'s own document', (tester) async {
    final auth = FakeAuth(const AppUser(uid: 'u7', email: 'a@b.co'));
    final asked = <String>[];
    await open(tester, auth, (uid) {
      asked.add(uid);
      return FakeCloud({'profile': savedProfile(name: uid == 'u7' ? 'Seven' : 'Other')});
    });
    expect(asked, ['u7']);
    expect(find.text('Welcome back, Seven'), findsOneWidget);
  });

  testWidgets('if the saved data cannot be read, no profile form is offered', (tester) async {
    final auth = FakeAuth(const AppUser(uid: 'u1', email: 'a@b.co'));
    await open(tester, auth, (_) => OfflineCloud());
    expect(find.text('Could not load your shelf'), findsOneWidget);
    expect(find.byType(ProfileSetupScreen), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });
}
