import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/art.dart';
import '../ui/kit.dart';

/// A round profile photo with the person's initials underneath, so a missing or slow photo still looks right.
class PersonPhoto extends StatelessWidget {
  const PersonPhoto({super.key, required this.name, this.url, this.size = 64, this.color});
  final String name;
  final String? url;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: ClipOval(
      child: Stack(
        fit: StackFit.expand,
        children: [
          Avatar(name, color: color ?? hsl(name.hashCode.abs(), 35, 32), size: size),
          if (url != null) RemoteArt(url!),
        ],
      ),
    ),
  );
}

/// The "Cast and crew" row on a title: each person opens their page.
class CastCrew extends StatelessWidget {
  const CastCrew(this.show, {super.key});
  final Show show;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final list = show.credited;
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const H2('Cast and crew', top: 24),
        HRow(
          arrows: false, // the desktop layout shows no scroll arrows on the cast rail
          children: [
            for (final (i, p) in list.indexed)
              Tap(
                label: '${p.name}. See everything they have worked on',
                onTap: () => openPerson(context, p),
                child: SizedBox(
                  width: 84,
                  child: Column(
                    children: [
                      PersonPhoto(name: p.name, url: p.photo, color: hsl(show.h + i * 70, 35, 32)),
                      const SizedBox(height: 8),
                      Text(
                        p.name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ts(13, w: FontWeight.w600, height: 1.25),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        p.role.isNotEmpty ? p.role : (i == 0 ? 'Lead' : (i < 3 ? 'Supporting' : 'Featured')),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: ts(12, color: c.sub, height: 1.25),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

String _day(DateTime d) => '${d.day} ${monthNames[d.month - 1].substring(0, 3)} ${d.year}';

/// Everything one person is credited on, with the titles on your shelf marked.
class PersonScreen extends StatefulWidget {
  const PersonScreen({super.key, required this.person});
  final Person person;

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  late Future<PersonPage> _page = Tmdb.instance.person(widget.person);
  int _tab = 0; // 0 = acting, 1 = directing and writing
  bool _watchedOnly = false, _fullBio = false;

  void _retry() => setState(() => _page = Tmdb.instance.person(widget.person));

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;
    return FutureBuilder<PersonPage>(
      future: _page,
      builder: (context, snap) {
        final page = snap.data;
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.only(top: top + 16),
                child: px(
                  Row(
                    children: [
                      IconBtn(I.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
                      const SizedBox(width: 12),
                      Expanded(child: H1(page?.name ?? widget.person.name, size: 24)),
                    ],
                  ),
                ),
              ),
            ),
            if (snap.hasError)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 40, 20, 0),
                  child: Column(
                    children: [
                      Text(
                        snap.error is TmdbException ? (snap.error as TmdbException).message : 'Could not load this page.',
                        textAlign: TextAlign.center,
                        style: ts(14, height: 1.5, color: c.sub),
                      ),
                      const SizedBox(height: 16),
                      SsButton(label: 'Try again', onTap: _retry),
                    ],
                  ),
                ),
              )
            else if (page == null)
              SliverToBoxAdapter(child: _loading(context))
            else
              ..._loaded(context, page),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        );
      },
    );
  }

  double _tileWidth(BuildContext context) => (MediaQuery.sizeOf(context).width - 40 - 24) / 3;

  Widget _loading(BuildContext context) {
    final w = _tileWidth(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Wrap(
        spacing: 12,
        runSpacing: 16,
        children: [for (var i = 0; i < 9; i++) Shimmer(width: w, height: w * 1.5 + 30, radius: kRPoster)],
      ),
    );
  }

  List<Widget> _loaded(BuildContext context, PersonPage page) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final both = page.acting.isNotEmpty && page.crew.isNotEmpty;
    final tab = page.acting.isEmpty ? 1 : (page.crew.isEmpty ? 0 : _tab);
    final all = tab == 0 ? page.acting : page.crew;
    bool done(PersonCredit x) => s.status[x.show.id] == 'completed';
    bool going(PersonCredit x) => s.status[x.show.id] == 'watching';
    final watched = all.where(done).length;
    final watching = all.where(going).length;
    bool onShelf(PersonCredit x) => s.status[x.show.id] != null;
    final shown = _watchedOnly ? all.where(onShelf).toList() : all;
    final w = _tileWidth(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);

    final facts = [
      if (page.department.isNotEmpty) page.department,
      if (page.born != null) 'Born ${_day(page.born!)}',
      if (page.died != null) 'Died ${_day(page.died!)}',
      if (page.place.isNotEmpty) page.place,
    ];

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Row(
            children: [
              PersonPhoto(name: page.name, url: page.photo, size: 88, color: hsl(page.id, 35, 32)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [for (final (i, f) in facts.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 2), child: Text(f, style: ts(i == 0 ? 15 : 13, w: i == 0 ? FontWeight.w600 : FontWeight.w400, color: i == 0 ? c.text : c.sub, height: 1.35)))],
                ),
              ),
            ],
          ),
        ),
      ),
      if (page.bio.isNotEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(page.bio, maxLines: _fullBio ? null : 4, overflow: _fullBio ? null : TextOverflow.ellipsis, style: ts(14, height: 1.55, color: c.sub)),
                if (page.bio.length > 220)
                  Tap(
                    label: _fullBio ? 'Show less' : 'Read more',
                    onTap: () => setState(() => _fullBio = !_fullBio),
                    child: SizedBox(height: 44, child: Align(alignment: Alignment.centerLeft, child: Text(_fullBio ? 'Show less' : 'Read more', style: ts(14, w: FontWeight.w600, color: c.accentInk)))),
                  ),
              ],
            ),
          ),
        ),
      if (all.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 32, 20, 0),
            child: Text('TMDB has no credits for ${page.name} yet.', textAlign: TextAlign.center, style: ts(14, height: 1.5, color: c.sub)),
          ),
        )
      else ...[
        if (both)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
              child: Segmented(labels: const ['Acting', 'Directing and writing'], index: tab, onTap: (i) => setState(() => _tab = i)),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: cardDeco(c, kRCard),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('You have watched', style: ts(15, w: FontWeight.w600))),
                      Text('$watched of ${all.length}', style: ts(15, w: FontWeight.w700, color: c.accentInk, tab: true)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Bar(value: watched / all.length),
                  if (watching > 0) ...[const SizedBox(height: 8), Text('$watching more in progress', style: ts(13, color: c.sub))],
                ],
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 14),
            child: PillRow(
              children: [
                Pill('All ${all.length}', on: !_watchedOnly, onTap: () => setState(() => _watchedOnly = false)),
                Pill('On your shelf ${all.where(onShelf).length}', on: _watchedOnly, onTap: () => setState(() => _watchedOnly = true)),
              ],
            ),
          ),
        ),
        if (shown.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
              child: Text('None of their titles are on your shelf yet.', textAlign: TextAlign.center, style: ts(14, height: 1.5, color: c.sub)),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 12, mainAxisSpacing: 16, mainAxisExtent: w * 1.5 + 54 * scale),
              itemCount: shown.length,
              itemBuilder: (_, i) => _CreditTile(shown[i], w),
            ),
          ),
      ],
    ];
  }
}

class _CreditTile extends StatelessWidget {
  const _CreditTile(this.credit, this.width);
  final PersonCredit credit;
  final double width;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final t = credit.show;
    final st = s.status[t.id];
    final done = st == 'completed', going = st == 'watching';
    final year = credit.date?.year ?? t.year;
    final sub = [if (credit.role.isNotEmpty) credit.role, if (year > 0) '$year'].join(' · ');
    return Tap(
      label: '${t.title}${done ? ', watched' : (going ? ', watching' : '')}. Open',
      onTap: () => openTitle(context, t.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Stack(
              children: [
                Poster(t, width: width, radius: kRPoster),
                if (done || going)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(kRPoster), border: Border.all(color: c.accentInk, width: 2)),
                      ),
                    ),
                  ),
                if (done || going)
                  Positioned(
                    right: 6,
                    top: 6,
                    child: Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: done ? c.accent : const Color(0xB3101114)),
                      child: done ? Ic(I.check, size: 14, stroke: 2.6, color: c.onAccent) : Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: c.accentInk)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, w: FontWeight.w600)),
          if (sub.isNotEmpty) Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, color: c.sub)),
        ],
      ),
    );
  }
}
