import 'package:material_ui/material_ui.dart';

import '../account.dart';
import '../profile.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/avatars.dart';
import '../ui/kit.dart';
import 'account.dart';
import 'delete_account.dart';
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

/// One settings row: optional icon tile, title, a line of help, then a value, a control or a chevron.
/// With [onTap] the whole row is the 44px+ target and shows a chevron; without it the row is plain.
class _Row extends StatelessWidget {
  const _Row({required this.title, required this.subtitle, this.icon, this.leading, this.value, this.trailing, this.onTap});
  final String title, subtitle;

  /// Icon body from [I], drawn on a small tile. [leading] replaces the tile.
  final String? icon, value;
  final Widget? leading, trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final lead =
        leading ??
        (icon == null
            ? null
            : Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.isDark ? c.bg2 : c.bg, borderRadius: BorderRadius.circular(12)),
                child: Ic(icon!, size: 20, color: c.text),
              ));
    final row = Container(
      constraints: const BoxConstraints(minHeight: 68),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (lead != null) ...[lead, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: ts(16, w: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle, style: ts(13, color: c.sub, height: 1.35)),
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 8),
            Text(value!, style: ts(14, w: FontWeight.w500, color: c.sub)),
          ],
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
          if (onTap != null && trailing == null) ...[const SizedBox(width: 6), Ic(I.chevR, size: 20, color: c.sub)],
        ],
      ),
    );
    if (onTap == null) return row;
    return Tap(label: '$title. $subtitle', press: false, onTap: onTap, child: row);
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
          const H2('Profile'),
          _Group(
            children: [
              _Row(
                leading: ProfileAvatar(profile.avatar, size: 40, label: 'Your avatar'),
                title: 'Edit profile',
                subtitle: '${profile.displayName} · @${profile.username}',
                onTap: () => _editProfile(context, scope, profile),
              ),
            ],
          ),
        ],
        const AccountSection(),
        const H2('Look and feel'),
        _Group(
          children: [
            _Row(
              icon: s.dark ? I.moon : I.sun,
              title: 'Appearance & motion',
              subtitle: 'Theme, haptics, reduced motion',
              value: s.dark ? 'Dark' : 'Light',
              onTap: () => openAppearance(context),
            ),
          ],
        ),
        const H2('Data'),
        _Group(
          children: [
            _Row(icon: I.cloud, title: 'Data & sync', subtitle: _syncStatus(s), onTap: () => openDataSync(context)),
          ],
        ),
        if (scope?.user != null && scope?.deleteAccount != null) ...[
          const H2('Danger zone'),
          _Group(
            children: [
              _Row(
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
        const H2('Theme'),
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
        const H2('Motion and feel'),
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
        const H2('Where your data lives'),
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
