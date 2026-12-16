import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../link_opener.dart';
import '../state.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/art.dart';
import '../ui/kit.dart';

/// "Where to watch" on a title page: the services that carry it in the person's country.
/// Hidden without a TMDB key and when TMDB cannot answer, since nothing here is essential.
class WatchProvidersSection extends StatefulWidget {
  const WatchProvidersSection(this.show, {super.key});
  final Show show;

  @override
  State<WatchProvidersSection> createState() => _WatchProvidersSectionState();
}

class _WatchProvidersSectionState extends State<WatchProvidersSection> {
  /// The same region the suggestion rows use (see [AppState.region]), so they always agree.
  late String _region = AppScope.of(context).region.country;

  late Future<WatchProviders>? _future = _load();

  Future<WatchProviders>? _load() => Tmdb.instance.enabled && widget.show.isRemote ? Tmdb.instance.providers(widget.show, _region) : null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final now = AppScope.of(context).region.country;
    if (now != _region) {
      _region = now;
      _future = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final future = _future;
    if (future == null) return const SizedBox.shrink();
    final c = Ss.of(context);
    return FutureBuilder<WatchProviders>(
      future: future,
      builder: (context, snap) {
        if (snap.hasError) return const SizedBox.shrink();
        final loading = snap.connectionState != ConnectionState.done;
        final data = snap.data;
        final groups = [
          ('Stream', data?.stream ?? const <WatchProvider>[]),
          ('Free with ads', data?.free ?? const <WatchProvider>[]),
          ('Rent', data?.rent ?? const <WatchProvider>[]),
          ('Buy', data?.buy ?? const <WatchProvider>[]),
        ];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const H2('Where to watch'),
            if (loading)
              HRow(arrows: false, children: [for (var i = 0; i < 4; i++) const Shimmer(width: 64, height: 64)])
            else if (data == null || data.isEmpty)
              px(Text('Not listed on a streaming service in ${data?.region ?? _region} yet.', style: ts(14, color: c.sub, height: 1.4)))
            else
              for (final (label, list) in groups)
                if (list.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Text(label, style: ts(13, w: FontWeight.w600, color: c.sub)),
                  ),
                  HRow(arrows: false, children: [for (final p in list) _ProviderTile(p, link: data?.link)]),
                  const SizedBox(height: 14),
                ],
            if (!loading && data != null && !data.isEmpty && data.link != null) ...[
              px(
                Tap(
                  label: 'See all options on TMDB',
                  onTap: () => openLink(context, data.link!, failure: 'Could not open TMDB. The link is copied.'),
                  child: Container(
                    height: 48,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: c.isDark ? c.line : c.edge)),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('See all options', style: ts(15, w: FontWeight.w600)),
                        const SizedBox(width: 6),
                        Text('opens TMDB', style: ts(13, color: c.sub)),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (!loading) px(Text('Availability in ${data?.region ?? _region} from JustWatch, via TMDB.', style: ts(12, color: c.sub, height: 1.4))),
          ],
        );
      },
    );
  }
}

class _ProviderTile extends StatelessWidget {
  const _ProviderTile(this.provider, {this.link});
  final WatchProvider provider;

  /// Where tapping goes. Null leaves the tile plain.
  final Uri? link;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final logo = provider.logo;
    final tile = SizedBox(
      width: 76,
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Center(child: Text(initials(provider.name), style: ts(16, w: FontWeight.w700, color: c.sub))),
                if (logo != null) RemoteArt(logo),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            provider.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: ts(12, w: FontWeight.w500, height: 1.25),
          ),
        ],
      ),
    );
    final l = link;
    if (l == null) return tile;
    return Tap(label: '${provider.name}. See all options on TMDB', onTap: () => openLink(context, l, failure: 'Could not open TMDB. The link is copied.'), child: tile);
  }
}
