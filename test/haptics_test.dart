import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showshelf/haptics.dart';
import 'package:showshelf/state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <String>[];

  setUp(() {
    calls.clear();
    Haptics.enabled = true;
    Haptics.on = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') calls.add(call.arguments as String);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
    Haptics.enabled = true;
    Haptics.on = true;
  });

  test('single taps use the matching system feedback', () async {
    await Haptics.select();
    await Haptics.light();
    await Haptics.medium();
    expect(calls, ['HapticFeedbackType.selectionClick', 'HapticFeedbackType.lightImpact', 'HapticFeedbackType.mediumImpact']);
  });

  test('a finished series buzzes longer and harder than a season', () async {
    await Haptics.season();
    final season = List.of(calls);
    calls.clear();
    await Haptics.series();
    expect(season, ['HapticFeedbackType.mediumImpact', 'HapticFeedbackType.lightImpact']);
    expect(calls.length, greaterThan(season.length));
    expect(calls, contains('HapticFeedbackType.heavyImpact'));
  });

  test('nothing fires when the person turned haptics off', () async {
    Haptics.on = false;
    await Haptics.select();
    await Haptics.series();
    expect(calls, isEmpty);
  });

  test('nothing fires when the platform switch is off, and a failing platform never throws', () async {
    Haptics.enabled = false;
    await Haptics.light();
    expect(calls, isEmpty);
    Haptics.enabled = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => throw PlatformException(code: 'none'));
    await Haptics.light();
  });

  test('the haptics setting is saved with the library and restored', () {
    final a = AppState();
    addTearDown(a.dispose);
    expect(a.toCloud()['haptics'], isTrue);
    a.setHaptics(false);
    expect(Haptics.on, isFalse);
    final doc = a.toCloud();
    expect(doc['haptics'], isFalse);

    final b = AppState();
    addTearDown(b.dispose);
    b.applyCloud(doc);
    expect(b.haptics, isFalse);
    b.applyCloud({'v': 1}); // an old document without the key keeps the current value
    expect(b.haptics, isFalse);
  });
}
