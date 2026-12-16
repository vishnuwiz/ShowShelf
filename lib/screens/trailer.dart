import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data.dart';
import '../state.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/kit.dart';

/// Opens a link outside the app. Tests replace it so no real browser is started.
class LinkOpener {
  static Future<bool> Function(Uri uri) open = (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// "Watch trailer" on a title page. Nothing is drawn while TMDB is being asked, when the title has no
/// trailer, and when TMDB cannot answer, since a trailer is never essential.
class TrailerButton extends StatefulWidget {
  const TrailerButton(this.show, {super.key});
  final Show show;

  @override
  State<TrailerButton> createState() => _TrailerButtonState();
}

class _TrailerButtonState extends State<TrailerButton> {
  late final Future<Trailer?>? _future = Tmdb.instance.enabled && widget.show.isRemote ? Tmdb.instance.trailer(widget.show) : null;

  Future<void> _play(Trailer t) async {
    final s = AppScope.of(context);
    var opened = false;
    try {
      opened = await LinkOpener.open(t.uri);
    } catch (_) {}
    if (opened || !mounted) return;
    await Clipboard.setData(ClipboardData(text: t.uri.toString()));
    if (mounted) s.showToast('Could not open YouTube. The link is copied.');
  }

  @override
  Widget build(BuildContext context) {
    final future = _future;
    if (future == null) return const SizedBox.shrink();
    final c = Ss.of(context);
    return FutureBuilder<Trailer?>(
      future: future,
      builder: (context, snap) {
        final t = snap.data;
        if (snap.hasError || t == null) return const SizedBox.shrink();
        final label = t.teaser ? 'Watch teaser' : 'Watch trailer';
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: px(
            Tap(
              label: '$label on YouTube',
              onTap: () => _play(t),
              child: Container(
                height: 48,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: c.isDark ? c.line : c.edge)),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Ic(I.play, size: 18, fill: true, color: c.accentInk),
                    const SizedBox(width: 8),
                    Text(label, style: ts(15, w: FontWeight.w600)),
                    const SizedBox(width: 6),
                    Text('YouTube', style: ts(13, color: c.sub)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
