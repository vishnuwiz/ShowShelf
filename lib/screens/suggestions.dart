import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../region.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/kit.dart';
import 'location_flow.dart';

/// Rows for where the person lives: films in cinemas, popular on streaming and, for some countries, popular
/// in the local language. All of it comes from TMDB for a country; there is no city or cinema data, so
/// "in cinemas" is TMDB's now-playing list, not a local listing. Hidden when TMDB is not configured.
class LocalSuggestions extends StatelessWidget {
  const LocalSuggestions({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Tmdb.instance.enabled) return const SizedBox.shrink();
    final s = AppScope.of(context);
    final region = s.region;
    final languages = languagesFor(region.country, region.admin);
    // Re-keyed on the region so a new country starts its rows over.
    final tag = '${region.country}-${region.admin ?? ''}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SuggestionRow(key: ValueKey('cinemas-$tag'), title: 'In cinemas in ${region.name}', rowKey: Tmdb.suggestionKey('cinemas', region.country), load: () => Tmdb.instance.nowInCinemas(region.country)),
        _SuggestionRow(key: ValueKey('streaming-$tag'), title: 'Popular on streaming in ${region.name}', rowKey: Tmdb.suggestionKey('streaming', region.country), load: () => Tmdb.instance.popularOnStreaming(region.country)),
        if (languages.isNotEmpty)
          _SuggestionRow(
            key: ValueKey('local-$tag'),
            title: 'Popular in ${languages.map(languageName).join(', ')}',
            rowKey: Tmdb.suggestionKey('local', region.country, region.admin),
            load: () => Tmdb.instance.localPicks(region.country, region.admin),
          ),
        _Basis(region),
      ],
    );
  }
}

class _SuggestionRow extends StatefulWidget {
  const _SuggestionRow({super.key, required this.title, required this.rowKey, required this.load});
  final String title, rowKey;
  final Future<List<Show>> Function() load;

  @override
  State<_SuggestionRow> createState() => _SuggestionRowState();
}

class _SuggestionRowState extends State<_SuggestionRow> {
  late Future<List<Show>> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    return FutureBuilder<List<Show>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [H2(widget.title, top: 28), HRow(children: [for (var i = 0; i < 4; i++) const Shimmer(width: 112, height: 168)])],
          );
        }
        final error = Tmdb.instance.suggestionError(widget.rowKey);
        // Titles already on the shelf, rated or started are not suggested, the same rule as Random picks.
        final fresh = [for (final t in snap.data ?? const <Show>[]) if (!s.status.containsKey(t.id) && !s.ratings.containsKey(t.id)) t];
        if (error != null && fresh.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              H2(widget.title, top: 28),
              px(
                Tap(
                  label: 'Could not load ${widget.title}. Try again',
                  onTap: () => setState(() {
                    _future = widget.load();
                  }),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: cardDeco(c, 18),
                    child: Row(
                      children: [
                        Ic(I.alert, size: 20, color: c.sub),
                        const SizedBox(width: 10),
                        Expanded(child: Text(error, style: ts(13, color: c.sub, height: 1.35))),
                        Text('Try again', style: ts(14, w: FontWeight.w600, color: c.accentInk)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        if (fresh.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            H2(widget.title, top: 28),
            HRow(
              children: [
                for (final t in fresh)
                  PosterCard(
                    t,
                    key: ValueKey('${widget.rowKey}-${t.id}'),
                    width: 112,
                    onTap: () => openTitle(context, t.id),
                    caption: [if (t.r > 0) t.r.toStringAsFixed(1), if (t.year > 0) '${t.year}'].join(' · '),
                    star: c.sub,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// What the rows are based on, with "Improve suggestions" while the device language is all we have.
class _Basis extends StatefulWidget {
  const _Basis(this.region);
  final Region region;

  @override
  State<_Basis> createState() => _BasisState();
}

class _BasisState extends State<_Basis> {
  bool _busy = false;

  Future<void> _improve() async {
    final s = AppScope.of(context);
    setState(() => _busy = true);
    final outcome = await useMyLocation(context);
    if (!mounted) return;
    setState(() => _busy = false);
    final msg = outcome == null ? null : locationMessage(outcome);
    if (msg != null) s.showToast(msg);
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final canImprove = widget.region.source == RegionSource.device || widget.region.source == RegionSource.fallback;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('${widget.region.basedOn}. ', style: ts(12, color: c.sub, height: 1.4)),
          if (canImprove)
            Tap(
              label: 'Improve suggestions with your location',
              onTap: _busy ? null : () => unawaited(_improve()),
              child: SizedBox(height: 44, child: Center(child: Text('Improve suggestions', style: ts(13, w: FontWeight.w600, color: c.accentInk)))),
            ),
        ],
      ),
    );
  }
}
