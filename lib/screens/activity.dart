import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account.dart';
import '../data.dart';
import '../review_store.dart';
import '../shell.dart';
import '../theme.dart';
import '../ui/avatars.dart';
import '../ui/kit.dart';
import 'reviews.dart' show fmtDate;

/// What the notification says, in one sentence: "Otto replied to your review of Alpha Movie".
String activityText(ActivityItem a) {
  final who = a.displayName.isEmpty ? '@${a.username}' : a.displayName;
  final what = a.targetType == 'reply' ? 'your reply' : 'your review of ${a.titleName}';
  return '$who ${a.kind == 'like' ? 'liked' : 'replied to'} $what';
}

/// Header button on Home that opens [ActivityScreen] and shows a dot while something is unread.
/// Hidden when signed out or when reviews are unavailable.
class ActivityButton extends StatefulWidget {
  const ActivityButton({super.key});

  @override
  State<ActivityButton> createState() => _ActivityButtonState();
}

class _ActivityButtonState extends State<ActivityButton> {
  bool _unread = false;
  String? _loadedFor;

  Future<void> _check(String uid) async {
    _loadedFor = uid;
    try {
      final items = await ReviewStore.instance.activityFor(uid);
      if (mounted) setState(() => _unread = items.any((i) => !i.read));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final uid = AccountScope.maybeOf(context)?.user?.uid;
    if (uid == null || !ReviewStore.instance.available) return const SizedBox.shrink();
    if (_loadedFor != uid) WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_check(uid)));
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: IconBtn(
        I.chat,
        label: _unread ? 'Activity, new replies and likes' : 'Activity',
        badge: _unread,
        onTap: () async {
          await openActivity(context);
          if (mounted) unawaited(_check(uid));
        },
      ),
    );
  }
}

/// Replies and likes on your reviews, newest first. Opening it marks them all as seen.
class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});

  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  Future<List<ActivityItem>>? _future;
  Set<String> _wasUnread = {};

  Future<List<ActivityItem>> _load(String uid) async {
    final items = await ReviewStore.instance.activityFor(uid);
    _wasUnread = {for (final i in items) if (!i.read) i.id};
    unawaited(ReviewStore.instance.markActivityRead(items).catchError((_) {}));
    return items;
  }

  void _open(ActivityItem a) {
    if (remoteShows.containsKey(a.titleId)) {
      unawaited(openTitle(context, a.titleId));
    } else {
      openSearch(context, a.titleName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final uid = AccountScope.maybeOf(context)?.user?.uid;
    if (uid != null) _future ??= _load(uid);
    return ListView(
        padding: EdgeInsets.only(top: top + 16, bottom: 32),
        children: [
          px(
            Row(
              children: [
                IconBtn(I.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
                const SizedBox(width: 12),
                const Expanded(child: H1('Activity', size: 24)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_future == null)
            px(Text('Sign in to see replies and likes on your reviews.', style: ts(14, color: c.sub, height: 1.4)))
          else
            FutureBuilder<List<ActivityItem>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return px(Column(children: [for (var i = 0; i < 3; i++) const Padding(padding: EdgeInsets.only(bottom: 10), child: Shimmer(width: null, height: 76, radius: 20))]));
                }
                if (snap.hasError) {
                  return px(Text('Could not load your activity. Check your connection and try again.', style: ts(14, color: c.sub, height: 1.4)));
                }
                final items = snap.data ?? const <ActivityItem>[];
                if (items.isEmpty) {
                  return px(Text('Nothing yet. When someone replies to or likes your review, it shows up here.', style: ts(14, color: c.sub, height: 1.4)));
                }
                return Column(
                  children: [
                    for (final a in items)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                        child: Tap(
                          label: activityText(a),
                          onTap: () => _open(a),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: cardDeco(c, kRCard),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ProfileAvatar(a.avatar, size: 40),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(activityText(a), style: ts(14, w: _wasUnread.contains(a.id) ? FontWeight.w600 : FontWeight.w400, height: 1.35)),
                                      if (a.kind == 'reply' && a.snippet.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(a.snippet, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(13, color: c.sub, height: 1.35)),
                                      ],
                                      if (a.createdAt != null) ...[
                                        const SizedBox(height: 4),
                                        Text(fmtDate(a.createdAt!), style: ts(12, color: c.sub)),
                                      ],
                                    ],
                                  ),
                                ),
                                if (_wasUnread.contains(a.id))
                                  Container(margin: const EdgeInsets.only(left: 8, top: 4), width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: c.accentInk)),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
      ],
    );
  }
}
