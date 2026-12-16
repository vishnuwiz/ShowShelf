import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'state.dart';

/// Opens a link outside the app. Tests replace [open] so no real browser is started.
class LinkOpener {
  static Future<bool> Function(Uri uri) open = (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Opens [uri] in the browser or the matching app. When that fails the link is copied and a toast says so,
/// so the person can still paste it somewhere.
Future<void> openLink(BuildContext context, Uri uri, {String failure = 'Could not open the link. It is copied.'}) async {
  final s = AppScope.of(context);
  var opened = false;
  try {
    opened = await LinkOpener.open(uri);
  } catch (_) {}
  if (opened) return;
  await Clipboard.setData(ClipboardData(text: uri.toString()));
  s.showToast(failure);
}
