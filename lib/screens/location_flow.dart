import 'package:material_ui/material_ui.dart';

import '../region.dart';
import '../state.dart';
import '../theme.dart';

/// The only way location is ever requested. It starts when the person taps "Use my location" in Settings
/// or "Improve suggestions" under a suggestion row, never on launch:
/// a one-line explanation first, then the system prompt, then one coarse reading.
///
/// Returns null when the person says "Not now", otherwise how the lookup ended. On success the country and
/// state are saved; on anything else nothing changes and the app stays on the device language.
Future<LocationOutcome?> useMyLocation(BuildContext context) async {
  final s = AppScope.of(context);
  final c = Ss.of(context);
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: c.card,
      title: Text('Use your location?', style: ts(18, w: FontWeight.w700, color: c.text)),
      content: Text(
        'ShowShelf checks your approximate location once to find your country. Only the country and state are kept, not where you are.',
        style: ts(14, color: c.sub, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text('Not now', style: ts(15, w: FontWeight.w600, color: c.sub)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text('Continue', style: ts(15, w: FontWeight.w600, color: c.accentInk)),
        ),
      ],
    ),
  );
  if (go != true) return null;
  final fix = await RegionLocator.instance.locate();
  final place = fix.place;
  if (fix.outcome == LocationOutcome.ok && place != null) s.setGpsRegion(place);
  return fix.outcome;
}
