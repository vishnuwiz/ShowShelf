import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/art.dart';
import '../ui/kit.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Everything TMDB knows about one episode: still, air date, runtime, rating, full
/// synopsis, director, writers and guest stars. Marks it watched and steps to the
/// neighbouring episodes.
class EpisodeScreen extends StatelessWidget {
  const EpisodeScreen({super.key, required this.show, required this.season, required this.ep});
  final Show show;
  final int season, ep;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Tmdb.instance, builder: (context, _) => _page(context));

  /// The episode before or after this one, crossing season boundaries. Null at either end.
  (int, int)? _step(int dir) {
    var s = season, e = ep + dir;
    if (e < 1) {
      if (s <= 1) return null;
      s--;
      e = show.seasons[s - 1];
    } else if (e > show.seasons[s - 1]) {
      if (s >= show.seasons.length) return null;
      s++;
      e = 1;
    }
    return (s, e);
  }

  Widget _page(BuildContext context) {
    final app = AppScope.of(context);
    final c = Ss.of(context);
    final info = Tmdb.instance.episode(show, season, ep);
    final title = Tmdb.instance.titleOf(show, season, ep);
    final minutes = Tmdb.instance.minutesOf(show, season, ep);
    final watched = app.isWatched(show.id, season, ep);
    final air = info?.airDate;
    final overview = info?.overview ?? '';
    final prev = _step(-1), next = _step(1);
    final meta = [
      'Season $season · Episode $ep',
      if (air != null) '${air.day} ${_months[air.month - 1]} ${air.year}',
      if (minutes != null) '$minutes min',
    ].join(' · ');

    return ListView(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 16, bottom: 32),
      children: [
        px(
          Row(
            children: [
              IconBtn(I.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 12),
              Expanded(child: Text(show.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, color: c.sub))),
            ],
          ),
        ),
        const SizedBox(height: 12),
        px(
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ArtBox(
              Art(show.h + ep * 23 + season * 40, (ep + season) % 4),
              radius: 16,
              child: info?.still != null ? RemoteArt(info!.still!) : const SizedBox.shrink(),
            ),
          ),
        ),
        const SizedBox(height: 16),
        px(Text(title, style: ts(24, w: FontWeight.w700, height: 1.2))),
        const SizedBox(height: 6),
        px(Text(meta, style: ts(13, color: c.sub))),
        if (info?.rating != null) ...[
          const SizedBox(height: 10),
          px(
            Row(
              children: [
                Ic(I.star, size: 16, fill: true, color: c.accentInk),
                const SizedBox(width: 6),
                Text(info!.rating!.toStringAsFixed(1), style: ts(14, w: FontWeight.w600)),
                Flexible(child: Text(' / 10 · ${info.votes} ${info.votes == 1 ? 'vote' : 'votes'} on TMDB', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, color: c.sub))),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        px(
          Tap(
            label: watched ? 'Mark as unwatched' : 'Mark as watched',
            toggled: watched,
            onTap: () => app.toggleEp(show.id, season, ep),
            child: AnimatedContainer(
              duration: ms(context, 250),
              height: 52,
              decoration: BoxDecoration(
                color: watched ? c.card : c.accent,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: watched ? c.accentInk : c.edge),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Ic(watched ? I.check : I.plus, size: 20, color: watched ? c.accentInk : c.onAccent),
                  const SizedBox(width: 8),
                  Text(watched ? 'Watched' : 'Mark as watched', style: ts(15, w: FontWeight.w600, color: watched ? c.accentInk : c.onAccent)),
                ],
              ),
            ),
          ),
        ),
        const H2('Synopsis', top: 24, bottom: 8),
        px(
          Text(
            overview.isNotEmpty ? overview : 'No synopsis for this episode yet.',
            style: ts(14, color: overview.isNotEmpty ? c.text : c.sub, height: 1.5),
          ),
        ),
        if (info != null && info.directors.isNotEmpty) ..._credit('Directed by', info.directors, c),
        if (info != null && info.writers.isNotEmpty) ..._credit('Written by', info.writers, c),
        if (info != null && info.guests.isNotEmpty) ..._credit('Guest stars', info.guests, c),
        const SizedBox(height: 24),
        px(
          Row(
            children: [
              Expanded(child: _nav(context, 'Previous episode', prev)),
              const SizedBox(width: 10),
              Expanded(child: _nav(context, 'Next episode', next)),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _credit(String label, List<String> names, Ss c) => [
    H2(label, top: 20, bottom: 6),
    px(Text(names.join(', '), style: ts(14, height: 1.4))),
  ];

  Widget _nav(BuildContext context, String label, (int, int)? to) {
    final c = Ss.of(context);
    final enabled = to != null;
    return Tap(
      label: label,
      onTap: enabled ? () => openEpisode(context, show, to.$1, to.$2, replace: true) : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: cardDeco(c, 14),
          child: Text(enabled ? 'S${to.$1} E${to.$2}' : label, style: ts(14, w: FontWeight.w600)),
        ),
      ),
    );
  }
}
