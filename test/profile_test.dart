import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showshelf/auth_service.dart';
import 'package:showshelf/main.dart';
import 'package:showshelf/profile.dart';
import 'package:showshelf/screens/profile_setup.dart';
import 'package:showshelf/shell.dart';
import 'package:showshelf/ui/kit.dart';

import 'fakes.dart';

Future<void> start(WidgetTester tester, FakeProfiles profiles, {String uid = 'u1'}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ShowShelfRoot(auth: FakeAuth(AppUser(uid: uid, email: 'tess@example.com')), storeFor: (_) => NullCloud(), profileFor: (_) => profiles),
  );
  await tester.pumpAndSettle();
}

/// Ends a test by removing the app, so the library's save timer is cancelled.
Future<void> close(WidgetTester tester) => tester.pumpWidget(const SizedBox());

Finder button(String label) => find.widgetWithText(SsButton, label);
Finder field(int i) => find.byType(TextField).at(i);

/// The save button sits below the avatar grid.
Future<void> tapSave(WidgetTester tester, String label) async {
  await tester.scrollUntilVisible(button(label), 200, scrollable: find.byType(Scrollable).first);
  await tester.tap(button(label));
  await tester.pumpAndSettle();
}

void main() {
  test('usernames are checked before saving', () {
    expect(usernameError('ab'), 'At least 3 characters.');
    expect(usernameError('a' * 21), 'At most 20 characters.');
    expect(usernameError('Tess W'), 'Use letters, numbers and underscores only.');
    expect(usernameError('tess_w2'), isNull);
    expect(displayNameError(''), 'Enter a name.');
    expect(displayNameError('Tess'), isNull);
  });

  test('a profile reads back what it saved', () {
    const p = Profile(username: 'tess_w', displayName: 'Tess', avatar: 4);
    final back = Profile.fromJson({...p.toJson(), 'joined': DateTime(2026, 11, 30)});
    expect(back.username, 'tess_w');
    expect(back.displayName, 'Tess');
    expect(back.avatar, 4);
    expect(back.joined, DateTime(2026, 11, 30));
  });

  testWidgets('a first sign-in asks for a profile, checks it, then opens the app', (tester) async {
    final profiles = FakeProfiles(taken: {'taken_one'});
    await start(tester, profiles);
    expect(find.text('Create your profile'), findsOneWidget);
    expect(find.byType(Shell), findsNothing);

    await tapSave(tester, 'Continue');
    await tester.scrollUntilVisible(find.text('Enter a name.'), -200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Enter a name.'), findsOneWidget);
    expect(find.text('At least 3 characters.'), findsOneWidget);
    expect(profiles.saves, isEmpty);

    await tester.enterText(field(0), 'Tess');
    await tester.enterText(field(1), 'taken_one');
    await tapSave(tester, 'Continue');
    await tester.scrollUntilVisible(find.text('That username is taken. Try another.'), -200, scrollable: find.byType(Scrollable).first);
    expect(find.text('That username is taken. Try another.'), findsOneWidget);

    await tester.enterText(field(1), 'Tess_W'); // stored lowercase
    await tester.scrollUntilVisible(find.bySemanticsLabel('Avatar 5'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.bySemanticsLabel('Avatar 5'));
    await tapSave(tester, 'Continue');

    expect(profiles.saved?.username, 'tess_w');
    expect(profiles.saved?.displayName, 'Tess');
    expect(profiles.saved?.avatar, 4);
    expect(find.byType(Shell), findsOneWidget);
    expect(find.text('Welcome back, Tess'), findsOneWidget);
    await close(tester);
  });

  testWidgets('someone with a profile goes straight to the app', (tester) async {
    await start(tester, FakeProfiles.ready());
    expect(find.byType(ProfileSetupScreen), findsNothing);
    expect(find.text('Welcome back, Tess'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a profile that cannot be read offers a retry', (tester) async {
    final profiles = FakeProfiles(saved: const Profile(username: 'tester', displayName: 'Tess', avatar: 0), failLoad: true);
    await start(tester, profiles);
    expect(find.text("Couldn't load your profile"), findsOneWidget);
    expect(find.byType(ProfileSetupScreen), findsNothing); // never asks to create one over a failed read
    profiles.failLoad = false;
    await tester.tap(button('Try again'));
    await tester.pumpAndSettle();
    expect(find.byType(Shell), findsOneWidget);
    await close(tester);
  });

  testWidgets('the profile can be edited from the Profile tab', (tester) async {
    final profiles = FakeProfiles.ready();
    await start(tester, profiles);
    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Edit profile'), findsOneWidget);
    await tester.enterText(field(0), 'Tessa');
    await tapSave(tester, 'Save changes');
    expect(profiles.saves.single.$2, 'tester'); // the old username is released if it changed
    expect(find.byType(ProfileSetupScreen), findsNothing);
    expect(find.text('Tessa'), findsOneWidget);
    await close(tester);
  });
}
