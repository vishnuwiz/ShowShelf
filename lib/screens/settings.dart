import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account.dart';
import '../countries.dart';
import '../profile.dart';
import '../region.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/avatars.dart';
import '../ui/kit.dart';
import 'account.dart';
import 'delete_account.dart';
import 'location_flow.dart';
import 'profile_setup.dart';

/// Frame shared by the settings screens: round back button, Poppins title, then [children].
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ListView(
      padding: EdgeInsets.only(top: top + 16, bottom: 32),
      children: [
        px(
          Row(
            children: [
              IconBtn(I.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 12),
              Expanded(child: H1(title, size: 24)),
            ],
          ),
        ),
        ...children,
      ],
    );
  }
}

/// Rows on one card, split by hairlines.
class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return px(
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: cardDeco(c, kRCard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) Container(height: 1, color: c.line),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// The red used for things that cannot be undone. Dark and light versions both clear 4.5:1 on their cards.
Color _danger(Ss c) => c.isDark ? const Color(0xFFFF7B7B) : const Color(0xFFC62828);

/// One settings row: an icon tile, the title, the current value as a small pill, a line of help, then a
/// control or a chevron. The value sits under the title instead of beside it, so a long value such as
/// "United States, from your device" never squeezes the title.
/// With [onTap] the whole row is the 44px+ target and shows a chevron; without it the row is plain.
class _Row extends StatelessWidget {
  const _Row({required this.title, required this.subtitle, this.icon, this.leading, this.value, this.trailing, this.onTap, this.destructive = false});
  final String title, subtitle;

  /// Icon body from [I], drawn on a small tile. [leading] replaces the tile.
  final String? icon, value;
  final Widget? leading, trailing;
  final VoidCallback? onTap;

  /// Draws the row in red, for deleting things.
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final tint = destructive ? _danger(c) : null;
    final lead =
        leading ??
        (icon == null
            ? null
            : Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tint?.withValues(alpha: .14) ?? (c.isDark ? c.bg2 : c.bg),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Ic(icon!, size: 20, color: tint ?? c.text),
              ));
    final row = Container(
      constraints: const BoxConstraints(minHeight: 68),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          if (lead != null) ...[lead, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: ts(16, w: FontWeight.w600, color: tint)),
                if (value != null) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: c.accentInk.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
                    child: Text(value!, style: ts(13, w: FontWeight.w600, color: c.accentInk)),
                  ),
                ],
                const SizedBox(height: 4),
                Text(subtitle, style: ts(13, color: c.sub, height: 1.35)),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          if (onTap != null && trailing == null) ...[const SizedBox(width: 6), Ic(I.chevR, size: 20, color: tint ?? c.sub)],
        ],
      ),
    );
    if (onTap == null) return row;
    return Tap(label: '$title. ${value == null ? '' : '$value. '}$subtitle', press: false, onTap: onTap, child: row);
  }
}

/// Who is signed in: the avatar, the name with the handle under it, and an "Edit profile" pill.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.profile, required this.onTap});
  final Profile profile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return px(
      Tap(
        label: 'Edit profile. ${profile.displayName}, @${profile.username}',
        press: false,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: cardDeco(c, kRCard),
          child: Row(
            children: [
              ProfileAvatar(profile.avatar, size: 56, label: 'Your avatar'),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(profile.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(17, w: FontWeight.w700, ls: -.01)),
                    const SizedBox(height: 2),
                    Text('@${profile.username}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, color: c.sub)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.accentInk.withValues(alpha: .12), borderRadius: BorderRadius.circular(18)),
                child: Text('Edit profile', style: ts(13, w: FontWeight.w700, color: c.accentInk)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A half-width card for a setting you glance at: the icon and the current value on top, the title and a
/// line of help below. Two sit side by side and stretch to the same height.
class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, required this.value, required this.lines, required this.onTap});
  final String icon, title, value;
  final List<String> lines;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Tap(
      label: '$title. $value. ${lines.join('. ')}',
      press: false,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 132),
        padding: const EdgeInsets.all(14),
        decoration: cardDeco(c, kRCard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.isDark ? c.bg2 : c.bg, borderRadius: BorderRadius.circular(10)),
                  child: Ic(icon, size: 20, color: c.accentInk),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(value, textAlign: TextAlign.end, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, w: FontWeight.w700, color: c.accentInk)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(15, w: FontWeight.w600, height: 1.25)),
            for (final line in lines) ...[
              const SizedBox(height: 4),
              Text(line, style: ts(12, color: c.sub, height: 1.35)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Short sync status shared by the Settings list and the Data & sync screen.
String _syncStatus(AppState s) {
  if (s.cloud == null) return 'Saved on this device only';
  return s.hasUnsaved ? 'Changes waiting to sync' : 'All changes synced';
}

/// Settings home: profile, account, appearance and data, in grouped rows.
/// Everything here changes the same [AppState] values the Profile screen does.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _editProfile(BuildContext context, AccountScope scope, Profile p) => Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => ProfileSetupScreen(store: scope.profiles!, initial: p, onSaved: (np) => scope.setProfile?.call(np)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final scope = AccountScope.maybeOf(context);
    final profile = scope?.profile;

    return _Page(
      title: 'Settings',
      children: [
        if (scope != null && profile != null && scope.profiles != null) ...[
          const SizedBox(height: 20),
          _ProfileCard(profile: profile, onTap: () => _editProfile(context, scope, profile)),
        ],
        const AccountSection(),
        const SectionLabel('Look and feel'),
        px(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _Tile(
                    icon: s.dark ? I.moon : I.sun,
                    title: 'Appearance & motion',
                    value: s.dark ? 'Dark' : 'Light',
                    lines: const ['Theme, haptics, reduced motion'],
                    onTap: () => openAppearance(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _Tile(
                    icon: I.globe,
                    title: 'Region',
                    value: s.region.country,
                    lines: ['${s.region.name}, ${s.region.sourceLabel}', 'Where your suggestions come from'],
                    onTap: () => openRegion(context),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SectionLabel('Data'),
        _Group(
          children: [
            _Row(icon: I.cloud, title: 'Data & sync', subtitle: _syncStatus(s), onTap: () => openDataSync(context)),
          ],
        ),
        if (scope?.user != null && scope?.deleteAccount != null) ...[
          const SectionLabel('Danger zone'),
          _Group(
            children: [
              _Row(
                destructive: true,
                icon: I.trash,
                title: 'Delete account',
                subtitle: 'Removes your shelf, profile and reviews for good',
                onTap: () => confirmDeleteAccount(context),
              ),
            ],
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
          child: Text(
            'Posters and movie data from TMDB. This product uses the TMDB API but is not endorsed or certified by TMDB.',
            textAlign: TextAlign.center,
            style: ts(12, color: c.sub, height: 1.4),
          ),
        ),
      ],
    );
  }
}

/// Theme, haptics and a read-out of the device's reduced-motion setting.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final reduced = MediaQuery.of(context).disableAnimations;

    return _Page(
      title: 'Appearance & motion',
      children: [
        const SectionLabel('Theme'),
        px(
          Container(
            padding: const EdgeInsets.all(12),
            decoration: cardDeco(c, kRCard),
            child: Segmented(
              labels: const ['Dark', 'Light'],
              icons: const [I.moon, I.sun],
              index: s.dark ? 0 : 1,
              track: c.bg,
              onTap: (i) => s.setDark(i == 0),
            ),
          ),
        ),
        const SectionLabel('Motion and feel'),
        _Group(
          children: [
            _Row(
              title: 'Haptic feedback',
              subtitle: 'A tap you can feel on ticks, stars and finished series.',
              trailing: SsSwitch(on: s.haptics, label: 'Haptic feedback', onTap: () => s.setHaptics(!s.haptics)),
            ),
            _Row(
              title: 'Reduce motion',
              subtitle: 'Follows your device. When it is on, animations play as instant changes.',
              value: reduced ? 'On' : 'Off',
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
          child: Text('Theme and haptics are saved with your library.', style: ts(12, color: c.sub, height: 1.4)),
        ),
      ],
    );
  }
}

/// Where the library is saved, whether it is up to date, and a button to save it now.
class DataSyncScreen extends StatefulWidget {
  const DataSyncScreen({super.key});
  @override
  State<DataSyncScreen> createState() => _DataSyncScreenState();
}

class _DataSyncScreenState extends State<DataSyncScreen> {
  bool _busy = false, _justSynced = false, _failed = false;

  Future<void> _sync(AppState s) async {
    setState(() {
      _busy = true;
      _failed = false;
      _justSynced = false;
    });
    await s.flush();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = s.hasUnsaved; // flush keeps the changes marked unsaved when the write fails
      _justSynced = !s.hasUnsaved;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final online = s.cloud != null;

    final String title, detail;
    if (!online) {
      title = 'Saved on this device only';
      detail = 'Sign in to keep your shelf on every device.';
    } else if (_busy) {
      title = 'Syncing…';
      detail = 'This usually takes a few seconds.';
    } else if (_failed) {
      title = 'Could not sync';
      detail = 'Check your connection and try again. Your changes are kept and retry on the next change.';
    } else if (s.hasUnsaved) {
      title = 'Changes waiting to sync';
      detail = 'They are saved a moment after your last change.';
    } else {
      title = 'All changes synced';
      detail = _justSynced ? 'Synced just now' : 'Your shelf is saved to your account.';
    }

    return _Page(
      title: 'Data & sync',
      children: [
        const SizedBox(height: 20),
        px(
          Container(
            padding: const EdgeInsets.all(24),
            decoration: cardDeco(c, kRHero),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: c.accentInk.withValues(alpha: .14)),
                    child: Ic(online ? I.cloud : I.phone, size: 32, color: c.accentInk),
                  ),
                ),
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Column(
                    children: [
                      Text(title, textAlign: TextAlign.center, style: hd(20, height: 1.2)),
                      const SizedBox(height: 4),
                      Text(detail, textAlign: TextAlign.center, style: ts(14, color: c.sub, height: 1.4)),
                    ],
                  ),
                ),
                if (online) ...[
                  const SizedBox(height: 20),
                  SsButton(label: 'Sync now', busy: _busy, leading: Ic(I.refresh, size: 20, color: c.onAccent), onTap: () => _sync(s)),
                ],
              ],
            ),
          ),
        ),
        const SectionLabel('Where your data lives'),
        _Group(
          children: [
            if (online)
              const _Row(
                icon: I.cloud,
                title: 'Your account',
                subtitle: 'Watchlist, statuses, ratings, watched episodes, reminders, recent searches, theme and haptics follow you to every device you sign in on.',
              )
            else
              const _Row(icon: I.phone, title: 'This device only', subtitle: 'Your shelf is not backed up online.'),
          ],
        ),
      ],
    );
  }
}

/// Where suggestions come from: location (opt-in), a country picked by hand, or the device setting.
class RegionScreen extends StatefulWidget {
  const RegionScreen({super.key});
  @override
  State<RegionScreen> createState() => _RegionScreenState();
}

class _RegionScreenState extends State<RegionScreen> {
  final _search = TextEditingController();
  bool _busy = false, _noBrowserSettings = false;
  LocationOutcome? _problem;
  static const _shown = 40;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _toggle(AppState s) async {
    if (s.useLocation) {
      s.clearGpsRegion(); // also deletes the stored country and state
      setState(() => _problem = null);
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
      _noBrowserSettings = false;
    });
    final outcome = await useMyLocation(context);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = outcome == LocationOutcome.ok ? null : outcome;
    });
  }

  Future<void> _openSettings() async {
    final opened = await RegionLocator.instance.position.openSettings();
    if (mounted && !opened) setState(() => _noBrowserSettings = true);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final region = s.region;
    final matches = searchCountries(_search.text);
    final problem = _problem == null ? null : locationMessage(_problem!);

    return _Page(
      title: 'Region',
      children: [
        px(Text('${region.name}, ${region.sourceLabel}. Suggestions on Home and Discover, and where to watch, use this country.', style: ts(14, color: c.sub, height: 1.4))),
        const SectionLabel('Location'),
        _Group(
          children: [
            _Row(
              title: 'Use my location',
              subtitle: 'Finds your country once, from an approximate location. Off by default.',
              trailing: SsSwitch(on: s.useLocation, label: 'Use my location', onTap: _busy ? () {} : () => unawaited(_toggle(s))),
            ),
            _Row(
              title: 'Use device setting',
              subtitle: 'Follow your device language and forget any chosen country or location',
              onTap: () {
                s.useDeviceRegion();
                setState(() => _problem = null);
              },
            ),
          ],
        ),
        if (problem != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Semantics(
              liveRegion: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(problem, style: ts(13, color: c.sub, height: 1.4)),
                  if (_problem == LocationOutcome.deniedForever)
                    Tap(
                      label: 'Open settings',
                      onTap: () => unawaited(_openSettings()),
                      child: SizedBox(height: 44, child: Align(alignment: Alignment.centerLeft, child: Text('Open settings', style: ts(14, w: FontWeight.w600, color: c.accentInk)))),
                    ),
                  if (_noBrowserSettings) Text("Allow location for this site in your browser's site settings, then try again.", style: ts(13, color: c.sub, height: 1.4)),
                ],
              ),
            ),
          ),
        const SectionLabel('Choose a country'),
        px(SearchField(controller: _search, hint: 'Search countries', height: 48, radius: 16, fontSize: 16)),
        const SizedBox(height: 12),
        if (matches.isEmpty)
          px(Text('No country matches that.', style: ts(14, color: c.sub)))
        else
          _Group(
            children: [
              for (final e in matches.take(_shown))
                _Row(
                  title: e.value,
                  subtitle: e.key,
                  trailing: region.source == RegionSource.manual && region.country == e.key ? Ic(I.check, size: 22, color: c.accentInk) : null,
                  onTap: () => s.setRegionManual(e.key),
                ),
            ],
          ),
        if (matches.length > _shown)
          Padding(padding: const EdgeInsets.fromLTRB(24, 8, 24, 0), child: Text('Type to narrow the list.', style: ts(12, color: c.sub))),
        const SectionLabel('Privacy'),
        px(
          Text(
            'With "Use my location", ShowShelf reads one approximate position, only when you turn it on. The coordinates go to BigDataCloud, a reverse-geocoding service, to find your country and state. Only that country and state are kept: the coordinates are not stored or synced. TMDB is only sent the country code. Nothing is tracked in the background. TMDB has no cinema data, so ShowShelf cannot tell you what is showing near you.',
            style: ts(12, color: c.sub, height: 1.5),
          ),
        ),
      ],
    );
  }
}
