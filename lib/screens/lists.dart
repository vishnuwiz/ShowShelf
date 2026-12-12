import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../account.dart';
import '../data.dart';
import '../list_store.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/kit.dart';

bool _canUseLists(BuildContext context) => ListStore.instance.available && AccountScope.maybeOf(context)?.user != null;

/// The name lists are shared under: your username, or a blank when there is no profile yet.
String _ownerName(BuildContext context) => AccountScope.maybeOf(context)?.profile?.username ?? '';

class _Header extends StatelessWidget {
  const _Header(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => px(
    Row(
      children: [
        IconBtn(I.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
        const SizedBox(width: 12),
        Expanded(child: H1(title, size: 24)),
      ],
    ),
  );
}

Widget _note(BuildContext context, String text) => px(Text(text, style: ts(14, color: Ss.of(context).sub, height: 1.4)));

/// A one-line text box in the app's look.
class _Field extends StatelessWidget {
  const _Field({required this.controller, required this.hint, this.onSubmitted, this.maxLength});
  final TextEditingController controller;
  final String hint;
  final VoidCallback? onSubmitted;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      constraints: const BoxConstraints(minHeight: 48),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.cardEdge)),
      child: TextField(
        controller: controller,
        maxLength: maxLength,
        buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
        onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
        style: ts(15, color: c.text),
        decoration: InputDecoration.collapsed(hintText: hint, hintStyle: ts(15, color: c.sub)),
      ),
    );
  }
}

String _count(int n) => '$n ${n == 1 ? 'title' : 'titles'}';

/// Your lists, a box to start a new one, and a box to open someone else's by its code.
class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key});

  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> {
  final _name = TextEditingController(), _code = TextEditingController();
  Future<List<ShowList>>? _future;
  String? _error, _codeError;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  void _reload(String uid) {
    setState(() {
      _future = ListStore.instance.mine(uid);
    });
  }

  Future<void> _create(String uid) async {
    final err = ShowList.nameError(_name.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final made = await ListStore.instance.save(ShowList(owner: uid, ownerName: _ownerName(context), name: _name.text.trim()));
      _name.clear();
      if (!mounted) return;
      setState(() => _busy = false);
      await openListScreen(context, made);
      if (mounted) _reload(uid);
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not create the list. Check your connection and try again.';
        });
      }
    }
  }

  Future<void> _openCode() async {
    final code = _code.text.trim();
    if (code.isEmpty) return;
    setState(() => _codeError = null);
    try {
      final found = await ListStore.instance.byId(code);
      if (!mounted) return;
      if (found == null) {
        setState(() => _codeError = 'No list with that code, or it is private.');
        return;
      }
      _code.clear();
      await openListScreen(context, found);
    } catch (_) {
      if (mounted) setState(() => _codeError = 'Could not open it. Check your connection and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final uid = AccountScope.maybeOf(context)?.user?.uid;
    final usable = _canUseLists(context);
    if (usable) _future ??= ListStore.instance.mine(uid!);
    return ListView(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 16, bottom: 32),
      children: [
        const _Header('Lists'),
        const SizedBox(height: 16),
        if (!usable)
          _note(context, 'Sign in to make lists and share them.')
        else ...[
          px(
            Container(
              padding: const EdgeInsets.all(16),
              decoration: cardDeco(c, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('New list', style: ts(15, w: FontWeight.w600)),
                  const SizedBox(height: 10),
                  _Field(controller: _name, hint: 'Cozy rainy-day movies', maxLength: ShowList.maxName, onSubmitted: () => unawaited(_create(uid!))),
                  if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: ts(12, color: c.accentInk))),
                  const SizedBox(height: 10),
                  SsButton(label: 'Create list', busy: _busy, onTap: () => unawaited(_create(uid!))),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FutureBuilder<List<ShowList>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return px(Column(children: [for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.only(bottom: 10), child: Shimmer(width: null, height: 64, radius: 18))]));
              }
              if (snap.hasError) return _note(context, 'Could not load your lists. Check your connection and try again.');
              final lists = snap.data ?? const <ShowList>[];
              if (lists.isEmpty) return _note(context, 'No lists yet. Make one above, then add titles from any title\'s page.');
              return Column(
                children: [
                  for (final l in lists)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                      child: Tap(
                        label: 'Open ${l.name}',
                        onTap: () async {
                          await openListScreen(context, l);
                          if (mounted) _reload(uid!);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 64),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: cardDeco(c, 18),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, w: FontWeight.w600)),
                                    Text('${_count(l.items.length)} · ${l.isPublic ? 'Shared' : 'Private'}', style: ts(13, color: c.sub)),
                                  ],
                                ),
                              ),
                              Ic(I.chevR, size: 20, color: c.sub),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          px(
            Container(
              padding: const EdgeInsets.all(16),
              decoration: cardDeco(c, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Open a shared list', style: ts(15, w: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text('Paste the code someone sent you.', style: ts(13, color: c.sub)),
                  const SizedBox(height: 10),
                  _Field(controller: _code, hint: 'List code', onSubmitted: () => unawaited(_openCode())),
                  if (_codeError != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_codeError!, style: ts(12, color: c.accentInk))),
                  const SizedBox(height: 10),
                  SsButton(label: 'Open', secondary: true, onTap: () => unawaited(_openCode())),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// One list. The owner can share it, take titles out and delete it; everyone else just reads it.
class ListScreen extends StatefulWidget {
  const ListScreen({super.key, required this.list});
  final ShowList list;

  @override
  State<ListScreen> createState() => _ListScreenState();
}

class _ListScreenState extends State<ListScreen> {
  late ShowList _list = widget.list;
  bool _busy = false;

  Future<void> _change(ShowList next) async {
    if (_busy) return;
    final before = _list;
    setState(() {
      _list = next;
      _busy = true;
    });
    try {
      await ListStore.instance.save(next);
    } catch (_) {
      if (mounted) {
        setState(() => _list = before);
        AppScope.of(context).showToast('Could not save that. Check your connection.');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _delete() async {
    final c = Ss.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.card,
        title: Text('Delete "${_list.name}"?', style: ts(18, w: FontWeight.w700, color: c.text)),
        content: Text('Anyone you shared it with will no longer be able to open it.', style: ts(14, color: c.sub, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Cancel', style: ts(14, w: FontWeight.w600, color: c.text))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Delete', style: ts(14, w: FontWeight.w600, color: c.accentInk))),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    try {
      await ListStore.instance.delete(_list.id);
      if (mounted) Navigator.of(context).maybePop();
    } catch (_) {
      if (mounted) AppScope.of(context).showToast('Could not delete the list. Check your connection.');
    }
  }

  void _open(ListItem i) {
    if (remoteShows.containsKey(i.id)) {
      unawaited(openTitle(context, i.id));
    } else {
      openSearch(context, i.title);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final mine = AccountScope.maybeOf(context)?.user?.uid == _list.owner;
    return ListView(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 16, bottom: 32),
      children: [
        _Header(_list.name),
        const SizedBox(height: 6),
        px(Text([if (_list.ownerName.isNotEmpty) 'by @${_list.ownerName}', _count(_list.items.length)].join(' · '), style: ts(13, color: c.sub))),
        if (_list.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: px(Text(_list.description, style: ts(14, color: c.sub, height: 1.4)))),
        if (mine) ...[
          const SizedBox(height: 16),
          px(
            Container(
              padding: const EdgeInsets.all(16),
              decoration: cardDeco(c, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Share this list', style: ts(15, w: FontWeight.w600)),
                            Text('Anyone with the code can open it.', style: ts(13, color: c.sub)),
                          ],
                        ),
                      ),
                      SsSwitch(on: _list.isPublic, label: 'Share this list', onTap: () => unawaited(_change(_list.copyWith(isPublic: !_list.isPublic)))),
                    ],
                  ),
                  if (_list.isPublic) ...[
                    const SizedBox(height: 12),
                    SsButton(
                      label: 'Copy share code',
                      secondary: true,
                      onTap: () async {
                        final app = AppScope.of(context);
                        await Clipboard.setData(ClipboardData(text: _list.id));
                        app.showToast('Code copied. In ShowShelf, open Lists and paste it.');
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (_list.items.isEmpty)
          _note(context, mine ? 'Empty. Open a title and tap Add to list.' : 'Nothing in this list yet.')
        else
          for (final i in _list.items)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Container(
                padding: const EdgeInsets.only(left: 16),
                constraints: const BoxConstraints(minHeight: 56),
                decoration: cardDeco(c, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Tap(
                        label: 'Open ${i.title}',
                        onTap: () => _open(i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(i.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, w: FontWeight.w600)),
                              Text([if (i.year > 0) '${i.year}', i.kind == 'movie' ? 'Movie' : 'Series'].join(' · '), style: ts(12, color: c.sub)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (mine) IconBtn(I.x, label: 'Remove ${i.title}', onTap: () => unawaited(_change(_list.copyWith(items: [for (final x in _list.items) if (x.id != i.id) x])))),
                  ],
                ),
              ),
            ),
        if (mine) ...[
          const SizedBox(height: 16),
          px(SsButton(label: 'Delete list', secondary: true, onTap: () => unawaited(_delete()))),
        ],
      ],
    );
  }
}

/// "Add to list" on a title's page: opens [AddToListScreen]. Hidden when signed out or when lists are unavailable.
class AddToListButton extends StatelessWidget {
  const AddToListButton(this.show, {super.key});
  final Show show;

  @override
  Widget build(BuildContext context) {
    if (!_canUseLists(context)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: px(SsButton(label: 'Add to list', secondary: true, onTap: () => unawaited(openAddToList(context, show)))),
    );
  }
}

/// Tap a list to put this title in it or take it out. A new list can be made on the spot.
class AddToListScreen extends StatefulWidget {
  const AddToListScreen({super.key, required this.show});
  final Show show;

  @override
  State<AddToListScreen> createState() => _AddToListScreenState();
}

class _AddToListScreenState extends State<AddToListScreen> {
  final _name = TextEditingController();
  List<ShowList>? _lists;
  bool _failed = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_lists == null && !_failed) {
      final uid = AccountScope.maybeOf(context)?.user?.uid;
      if (uid != null) unawaited(_load(uid));
    }
  }

  Future<void> _load(String uid) async {
    try {
      final l = await ListStore.instance.mine(uid);
      if (mounted) setState(() => _lists = l);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _replace(ShowList l) => setState(() => _lists = [for (final x in _lists!) x.id == l.id ? l : x]);

  Future<void> _toggle(ShowList l) async {
    final item = ListItem.of(widget.show);
    if (!l.has(item.id) && l.items.length >= ShowList.maxItems) {
      AppScope.of(context).showToast('A list holds at most ${ShowList.maxItems} titles.');
      return;
    }
    final next = l.copyWith(items: l.has(item.id) ? [for (final x in l.items) if (x.id != item.id) x] : [...l.items, item]);
    _replace(next);
    try {
      await ListStore.instance.save(next);
    } catch (_) {
      if (mounted) {
        _replace(l);
        AppScope.of(context).showToast('Could not save that. Check your connection.');
      }
    }
  }

  Future<void> _create(String uid) async {
    final err = ShowList.nameError(_name.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() => _error = null);
    try {
      final made = await ListStore.instance.save(
        ShowList(owner: uid, ownerName: _ownerName(context), name: _name.text.trim(), items: [ListItem.of(widget.show)]),
      );
      _name.clear();
      if (mounted) setState(() => _lists = [made, ...?_lists]);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not create the list. Check your connection and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final uid = AccountScope.maybeOf(context)?.user?.uid;
    final lists = _lists;
    return ListView(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 16, bottom: 32),
      children: [
        const _Header('Add to list'),
        const SizedBox(height: 6),
        px(Text(widget.show.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, color: c.sub))),
        const SizedBox(height: 16),
        if (uid == null)
          _note(context, 'Sign in to make lists.')
        else if (_failed)
          _note(context, 'Could not load your lists. Check your connection and try again.')
        else if (lists == null)
          px(const Shimmer(width: null, height: 64, radius: 18))
        else ...[
          for (final l in lists)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Tap(
                label: l.has(widget.show.id) ? 'Remove from ${l.name}' : 'Add to ${l.name}',
                toggled: l.has(widget.show.id),
                onTap: () => unawaited(_toggle(l)),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 56),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: cardDeco(c, 16),
                  child: Row(
                    children: [
                      Expanded(child: Text(l.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, w: FontWeight.w600))),
                      if (l.has(widget.show.id)) Ic(I.check, size: 22, color: c.accentInk),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          px(
            Container(
              padding: const EdgeInsets.all(16),
              decoration: cardDeco(c, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('New list with this title', style: ts(15, w: FontWeight.w600)),
                  const SizedBox(height: 10),
                  _Field(controller: _name, hint: 'List name', maxLength: ShowList.maxName, onSubmitted: () => unawaited(_create(uid))),
                  if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: ts(12, color: c.accentInk))),
                  const SizedBox(height: 10),
                  SsButton(label: 'Create', secondary: true, onTap: () => unawaited(_create(uid))),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
