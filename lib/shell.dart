import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data.dart';
import 'haptics.dart';
import 'list_store.dart';
import 'review_store.dart';
import 'screens/activity.dart';
import 'screens/calendar.dart';
import 'screens/details.dart';
import 'screens/episode.dart';
import 'screens/discover.dart';
import 'screens/home.dart';
import 'screens/library.dart';
import 'screens/lists.dart';
import 'screens/people.dart';
import 'screens/person.dart';
import 'screens/profile.dart';
import 'screens/search.dart';
import 'screens/settings.dart';
import 'screens/stats.dart';
import 'screens/year_review.dart';
import 'state.dart';
import 'theme.dart';
import 'tmdb.dart';
import 'ui/brand_mark.dart';
import 'ui/confetti.dart';
import 'ui/kit.dart';
import 'ui/web_frame.dart';

/// Screen transition: fade plus a short rise (340ms).
Route<void> _route(Widget page) => PageRouteBuilder(
  pageBuilder: (_, _, _) => page,
  transitionDuration: const Duration(milliseconds: 340),
  reverseTransitionDuration: const Duration(milliseconds: 240),
  transitionsBuilder: (context, a, _, child) {
    if (MediaQuery.of(context).disableAnimations) return child;
    final t = CurvedAnimation(parent: a, curve: kEase);
    return FadeTransition(
      opacity: t,
      child: AnimatedBuilder(
        animation: t,
        builder: (_, c) => Transform.translate(offset: Offset(0, 14 * (1 - t.value)), child: c),
        child: child,
      ),
    );
  },
);

Future<void> openTitle(BuildContext context, String id) async {
  var t = byId(id);
  if (t.isRemote && !t.detailed) {
    // Searched titles load their runtime, cast and seasons the first time they open.
    final state = AppScope.of(context);
    try {
      t = await Tmdb.instance.details(t);
    } catch (e) {
      debugPrint('ShowShelf: could not load ${t.title}: $e');
    }
    if (!t.isMovie && t.seasons.isEmpty) {
      state.showToast('Could not load ${t.title}. Check your connection.');
      return;
    }
    if (!context.mounted) return;
  }
  Navigator.of(context).push(_route(t.isMovie ? MovieScreen(show: t) : SeriesScreen(show: t)));
}

/// Replies and likes on your reviews. Completes when the screen is closed.
/// Full details of one episode. [replace] swaps the current episode page for the next one,
/// so Back still returns to the series.
void openEpisode(BuildContext context, Show show, int season, int ep, {bool replace = false}) {
  final page = _route(EpisodeScreen(show: show, season: season, ep: ep));
  final nav = Navigator.of(context);
  replace ? nav.pushReplacement(page) : nav.push(page);
}

Future<void> openActivity(BuildContext context) => Navigator.of(context).push(_route(const ActivityScreen()));

/// A reviewer's page: their reviews and a Follow button.
Future<void> openReviewer(BuildContext context, UserReview r) => Navigator.of(context).push(
  _route(ReviewerScreen(uid: r.uid, username: r.username, displayName: r.displayName, avatar: r.avatar)),
);

/// The page of someone you follow.
Future<void> openFollowed(BuildContext context, Follow f) => Navigator.of(context).push(
  _route(ReviewerScreen(uid: f.followee, username: f.username, displayName: f.displayName, avatar: f.avatar)),
);

/// The people you follow and what they have reviewed lately.
Future<void> openFriends(BuildContext context) => Navigator.of(context).push(_route(const FriendsScreen()));

/// Cast and crew page: everything one person is credited on.
void openPerson(BuildContext context, Person p) => Navigator.of(context).push(_route(PersonScreen(person: p)));

void openSearch(BuildContext context, [String query = '']) => Navigator.of(context).push(_route(SearchScreen(initial: query)));

/// Settings and its two sub-screens, pushed on the current tab so the nav bar stays.
void openSettings(BuildContext context) => Navigator.of(context).push(_route(const SettingsScreen()));
void openAppearance(BuildContext context) => Navigator.of(context).push(_route(const AppearanceScreen()));
/// Your lists and a way to open a shared one by code.
Future<void> openLists(BuildContext context) => Navigator.of(context).push(_route(const ListsScreen()));
Future<void> openListScreen(BuildContext context, ShowList list) => Navigator.of(context).push(_route(ListScreen(list: list)));
Future<void> openAddToList(BuildContext context, Show show) => Navigator.of(context).push(_route(AddToListScreen(show: show)));
void openYearReview(BuildContext context) => Navigator.of(context).push(_route(const YearReviewScreen()));
void openStats(BuildContext context) => Navigator.of(context).push(_route(const StatsScreen()));
void openRegion(BuildContext context) => Navigator.of(context).push(_route(const RegionScreen()));
void openDataSync(BuildContext context) => Navigator.of(context).push(_route(const DataSyncScreen()));

const _tabs = [(I.home, 'Home'), (I.compass, 'Discover'), (I.library, 'Library'), (I.calendar, 'Calendar'), (I.user, 'Profile')];

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  // A fresh navigator (and key) per tab tap: switching tabs resets the stack.
  int _epoch = -1;
  var _nav = GlobalKey<NavigatorState>();

  /// Opens search inside the current tab so it keeps the shell's styling and the sidebar.
  void _search() {
    final nav = _nav.currentState;
    if (nav != null) {
      nav.push(_route(const SearchScreen()));
    } else {
      openSearch(context);
    }
  }

  Widget _root(int tab) => switch (tab) {
    0 => const HomeScreen(),
    1 => const DiscoverScreen(),
    2 => const LibraryScreen(),
    3 => const CalendarScreen(),
    _ => const ProfileScreen(),
  };

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    if (s.tabEpoch != _epoch) {
      _epoch = s.tabEpoch;
      _nav = GlobalKey<NavigatorState>();
    }
    // Keep next-episode and release dates in step with the shelf (a no-op when it has not changed).
    final shelf = [for (final t in s.library) if (s.status[t.id] != 'dropped') t];
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(Tmdb.instance.syncUpcoming(shelf)));
    final desktop = Bp.isDesktop(context);
    final content = Stack(
      children: [
        AnimatedSwitcher(
          duration: ms(context, 340),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, .017), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: kEase)),
              child: child,
            ),
          ),
          child: KeyedSubtree(
            key: ValueKey(_epoch),
            child: Navigator(
              key: _nav,
              onGenerateRoute: (_) => PageRouteBuilder(pageBuilder: (_, _, _) => _root(s.tab)),
            ),
          ),
        ),
        const _Overlays(),
        if (s.confetti) Positioned.fill(child: ConfettiBurst(key: ValueKey('confetti${s.confettiEpoch}'), seed: s.confettiEpoch)),
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: c.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_nav.currentState?.canPop() ?? false) {
            _nav.currentState!.pop();
          } else if (s.tab != 0) {
            s.setTab(0);
          } else {
            SystemNavigator.pop();
          }
        },
        child: CallbackShortcuts(
          // Ctrl K / Cmd K opens search, like a desktop app.
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): _search,
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _search,
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              body: DefaultTextStyle(
                style: TextStyle(fontFamily: 'Inter', fontSize: 15, color: c.text),
                child: desktop
                    ? Row(
                        children: [
                          _SideNav(index: s.tab, onTap: s.setTab, onSearch: _search),
                          // Content keeps a readable width on very wide windows.
                          Expanded(
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1240), child: SizedBox.expand(child: content)),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(child: content),
                          _NavBar(index: s.tab, onTap: s.setTab),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sidebar for wide windows: the five tabs, search, shelf counts and the theme switch.
/// Below the wide breakpoint it narrows to an icon rail.
class _SideNav extends StatelessWidget {
  const _SideNav({required this.index, required this.onTap, required this.onSearch});
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final s = AppScope.of(context);
    final wide = Bp.isWide(context);
    int count(String st) => s.status.values.where((v) => v == st).length;
    final shelf = [('Watching', count('watching'), c.accentInk), ('Completed', count('completed'), c.ok), ('Plan to watch', count('plan'), c.sub)];
    final pad = wide ? 16.0 : 12.0;

    Widget item({required String label, required String icon, required bool selected, required VoidCallback onTap, String? hint}) => Tap(
      label: label,
      selected: selected,
      press: false,
      onTap: onTap,
      child: AnimatedContainer(
        duration: ms(context, 250),
        height: 46,
        padding: EdgeInsets.symmetric(horizontal: wide ? 14 : 0),
        decoration: BoxDecoration(
          color: selected ? c.accentInk.withValues(alpha: .14) : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: wide ? MainAxisAlignment.start : MainAxisAlignment.center,
          children: [
            Ic(icon, size: 22, color: selected ? c.accentInk : c.sub),
            if (wide) ...[
              const SizedBox(width: 12),
              Expanded(
                child: Text(label, style: ts(14, w: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? c.accentInk : c.text)),
              ),
              if (hint != null) Text(hint, style: ts(12, color: c.sub)),
            ],
          ],
        ),
      ),
    );

    return Semantics(
      container: true,
      label: 'Main',
      child: Container(
        width: wide ? 248 : 84,
        padding: EdgeInsets.fromLTRB(pad, 24, pad, 20),
        decoration: BoxDecoration(
          color: c.bg2,
          border: Border(right: BorderSide(color: c.line)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: wide ? 8 : 0),
              child: Row(
                mainAxisAlignment: wide ? MainAxisAlignment.start : MainAxisAlignment.center,
                children: [
                  ShowShelfMark(width: 24, color: c.isDark ? kLime : c.accentInk),
                  if (wide) ...[
                    const SizedBox(width: 10),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: 'Show', style: TextStyle(color: c.text)),
                          TextSpan(text: 'Shelf', style: TextStyle(color: c.accentInk)),
                        ],
                        style: hd(21),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    item(label: 'Search', icon: I.search, selected: false, onTap: onSearch, hint: 'Ctrl K'),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _tabs.length; i++) ...[
                      item(
                        label: _tabs[i].$2,
                        icon: _tabs[i].$1,
                        selected: i == index,
                        onTap: () {
                          if (i != index) Haptics.select();
                          onTap(i);
                        },
                      ),
                      const SizedBox(height: 4),
                    ],
                    if (wide) ...[
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                        child: Text('MY SHELF', style: ts(11, w: FontWeight.w600, color: c.sub, ls: .12)),
                      ),
                      for (final r in shelf)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          child: Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(color: r.$3, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 10),
                              Expanded(child: Text(r.$1, style: ts(14, color: c.text))),
                              Text('${r.$2}', style: ts(13, color: c.sub, tab: true)),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            item(
              label: s.dark ? 'Dark theme' : 'Light theme',
              icon: s.dark ? I.moon : I.sun,
              selected: false,
              onTap: () => s.setDark(!s.dark),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Semantics(
      container: true,
      label: 'Main',
      child: Container(
        height: 62 + (bottom > 0 ? bottom : 12),
        padding: EdgeInsets.only(bottom: bottom > 0 ? bottom : 12),
        decoration: BoxDecoration(
          color: c.bg2,
          border: Border(top: BorderSide(color: c.line)),
        ),
        child: Row(
          children: [
            for (var i = 0; i < 5; i++)
              Expanded(
                child: Tap(
                  label: _tabs[i].$2,
                  selected: i == index,
                  press: false,
                  onTap: () {
                    if (i != index) Haptics.select();
                    onTap(i);
                  },
                  child: TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: i == index ? c.accentInk : c.sub),
                    duration: ms(context, 250),
                    builder: (_, col, _) => Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Active tab: a lime-tinted pill behind the icon.
                        AnimatedContainer(
                          duration: ms(context, 300),
                          curve: kSpringSoft,
                          width: 56,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: i == index ? c.accentInk.withValues(alpha: .14) : Colors.transparent,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Pop(trigger: i == index, child: Ic(_tabs[i].$1, size: 22, color: col)),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _tabs[i].$2,
                          style: ts(11, w: i == index ? FontWeight.w700 : FontWeight.w500, color: col),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Toast and "season complete" pill, 20px above the nav bar.
class _Overlays extends StatelessWidget {
  const _Overlays();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    return Positioned(
      left: 0,
      right: 0,
      bottom: 20,
      child: IgnorePointer(
        child: Center(
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (s.celebrate.isNotEmpty) ...[
                _Ring(key: ValueKey('ring${s.celebrate}'), color: c.accent),
                Entrance(
                  key: ValueKey(s.celebrate),
                  fx: Fx.pop,
                  duration: 500,
                  child: Semantics(
                    liveRegion: true,
                    child: Container(
                      height: 48,
                      padding: const EdgeInsets.fromLTRB(14, 0, 20, 0),
                      decoration: BoxDecoration(
                        color: c.accent,
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 24, offset: Offset(0, 8))],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          DrawCheck(color: c.onAccent),
                          const SizedBox(width: 10),
                          Text(
                            s.celebrate,
                            style: ts(15, w: FontWeight.w700, color: c.onAccent),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
              if (s.toast.isNotEmpty)
                Entrance(
                  key: ValueKey(s.toast),
                  fx: Fx.pop,
                  duration: 500,
                  child: Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      decoration: BoxDecoration(
                        color: c.text,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [BoxShadow(color: Color(0x4D000000), blurRadius: 24, offset: Offset(0, 8))],
                      ),
                      child: Text(
                        s.toast,
                        style: ts(14, w: FontWeight.w600, color: c.bg),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One expanding ring (no confetti).
class _Ring extends StatelessWidget {
  const _Ring({super.key, required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: ms(context, 900),
    curve: kEase,
    builder: (_, t, _) => Opacity(
      opacity: (.9 * (1 - t)).clamp(0, 1),
      child: Transform.scale(
        scale: .3 + 2.3 * t,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 2),
          ),
        ),
      ),
    ),
  );
}
