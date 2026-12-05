import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import 'kit.dart';

/// Shown where there is nothing to list yet. Says what is missing and what to do.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.actionLabel, this.onAction, this.padTop = 40});
  final String icon;
  final String title, message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final double padTop;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(32, padTop, 32, 24),
      child: Entrance(
        fx: Fx.pop,
        duration: 450,
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.card, shape: BoxShape.circle, border: Border.all(color: c.line)),
              child: Ic(icon, size: 34, color: c.accentInk),
            ),
            const SizedBox(height: 18),
            Text(title, textAlign: TextAlign.center, style: ts(19, w: FontWeight.w700, ls: -.02)),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Text(message, textAlign: TextAlign.center, style: ts(14, height: 1.5, color: c.sub)),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              Tap(
                onTap: onAction,
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(16), border: Border.all(color: c.edge)),
                  child: Text(actionLabel!, style: ts(15, w: FontWeight.w600, color: c.onAccent)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A row of poster-shaped placeholders while a poster row loads.
class PosterRowSkeleton extends StatelessWidget {
  const PosterRowSkeleton({super.key, this.width = 112, this.count = 4});
  final double width;
  final int count;

  @override
  Widget build(BuildContext context) => HRow(
    children: [
      for (var i = 0; i < count; i++)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Shimmer(width: width, height: width * 1.5, radius: 12),
            const SizedBox(height: 8),
            Shimmer(width: width * .8, height: 12, radius: 6),
            const SizedBox(height: 6),
            Shimmer(width: width * .5, height: 10, radius: 5),
          ],
        ),
    ],
  );
}

/// Placeholder for a TitleRow while a list loads.
class TitleRowSkeleton extends StatelessWidget {
  const TitleRowSkeleton({super.key, this.count = 3});
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Column(
      children: [
        for (var i = 0; i < count; i++)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: cardDeco(c, 18),
              child: const Row(
                children: [
                  Shimmer(width: 44, height: 66, radius: 8),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Shimmer(width: 150, height: 14, radius: 7), SizedBox(height: 8), Shimmer(width: 100, height: 11, radius: 5)],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Full-screen placeholder while the profile and library load after sign-in.
class BootSkeleton extends StatelessWidget {
  const BootSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: c.bg,
      body: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.only(top: top + 20),
        children: [
          px(
            const Row(
              children: [Shimmer(width: 44, height: 44, radius: 14), SizedBox(width: 12), Shimmer(width: 140, height: 20, radius: 8)],
            ),
          ),
          const SizedBox(height: 26),
          px(const Shimmer(width: 180, height: 28, radius: 10)),
          const SizedBox(height: 22),
          px(const Shimmer(width: null, height: 240, radius: 24)),
          const SizedBox(height: 26),
          const PosterRowSkeleton(),
        ],
      ),
    );
  }
}

/// Shown when the saved data could not be read, with a way to try again.
class LoadFailed extends StatelessWidget {
  const LoadFailed({super.key, required this.message, required this.onRetry, this.onSignOut});
  final String message;
  final VoidCallback onRetry;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            EmptyState(icon: I.x, title: 'Could not load your shelf', message: message, actionLabel: 'Try again', onAction: onRetry),
            if (onSignOut != null)
              Tap(
                press: false,
                onTap: onSignOut,
                child: SizedBox(height: 44, child: Center(child: Text('Sign out', style: ts(14, w: FontWeight.w600, color: c.sub)))),
              ),
          ],
        ),
      ),
    );
  }
}

/// A quiet card for a section with nothing in it yet.
class InlineNote extends StatelessWidget {
  const InlineNote({super.key, required this.icon, required this.title, required this.body});
  final String icon, title, body;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return px(
      Container(
        padding: const EdgeInsets.all(16),
        decoration: cardDeco(c, 18),
        child: Row(
          children: [
            Ic(icon, size: 24, color: c.accentInk),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: ts(15, w: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(body, style: ts(13, color: c.sub, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
