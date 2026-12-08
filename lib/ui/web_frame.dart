import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Layout breakpoints for the web build. Below [desktop] the app is the phone layout; from [desktop]
/// it gets a sidebar, and from [wide] a full sidebar with labels (below that it is an icon rail).
abstract final class Bp {
  static const desktop = 900.0;
  static const wide = 1200.0;
  static bool isDesktop(BuildContext context) => MediaQuery.sizeOf(context).width >= desktop;
  static bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= wide;
}

/// On a wide browser window the app is a phone-sized column in the middle of the page, so every
/// screen keeps the proportions it was designed for. On a phone or a narrow window it fills the page.
/// Only the sign-in and profile-setup pages use it; the signed-in app uses the sidebar layout in `shell.dart`.
/// Outside the web, or with [enabled] off, it adds nothing.
class WebFrame extends StatelessWidget {
  const WebFrame({super.key, required this.child, this.enabled = kIsWeb});
  final Widget child;
  final bool enabled;

  /// Widest the app gets inside the frame.
  static const width = 480.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (!enabled || mq.size.width < width + 48) return child;
    final c = Ss.of(context);
    final tall = mq.size.height >= 760;
    final height = tall ? mq.size.height - 48 : mq.size.height;
    return ColoredBox(
      color: c.isDark ? const Color(0xFF0B0C0F) : const Color(0xFFE7E8EC),
      child: Center(
        child: Container(
          width: width,
          height: height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: c.bg,
            borderRadius: BorderRadius.circular(tall ? 32 : 0),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 60, offset: Offset(0, 24))],
          ),
          foregroundDecoration: BoxDecoration(borderRadius: BorderRadius.circular(tall ? 32 : 0), border: Border.all(color: c.line)),
          child: MediaQuery(data: mq.copyWith(size: Size(width, height)), child: child),
        ),
      ),
    );
  }
}
