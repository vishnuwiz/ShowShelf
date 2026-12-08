import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showshelf/theme.dart';
import 'package:showshelf/ui/web_frame.dart';

Widget app({required bool enabled}) => MaterialApp(
  theme: buildTheme(Ss.dark),
  builder: (context, child) => WebFrame(enabled: enabled, child: child!),
  home: const SizedBox.expand(key: Key('page')),
);

void main() {
  testWidgets('a wide window shows the app as a phone-sized column', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(enabled: true));
    expect(tester.getSize(find.byKey(const Key('page'))).width, WebFrame.width);
  });

  testWidgets('a narrow window and non-web builds fill the screen', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(enabled: true));
    expect(tester.getSize(find.byKey(const Key('page'))).width, 390);

    tester.view.physicalSize = const Size(1400, 900);
    await tester.pumpWidget(app(enabled: false));
    expect(tester.getSize(find.byKey(const Key('page'))).width, 1400);
  });
}
