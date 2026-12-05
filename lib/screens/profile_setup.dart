import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../profile.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/avatars.dart';
import '../ui/kit.dart';

/// Create the profile (first sign-in) or edit it (from Profile).
/// Pick a picture from the grid, then a display name and a username.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key, this.editing = false});

  /// True when changing an existing profile: shows a back button and "Save".
  final bool editing;

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  // Lazy, because they read the saved profile from the app state (needs the context).
  late final _name = TextEditingController(text: AppScope.of(context).profile?.displayName ?? '');
  late final _user = TextEditingController(text: AppScope.of(context).profile?.username ?? '');
  late int _avatar = AppScope.of(context).profile?.avatar ?? 0;
  bool _tried = false, _busy = false;
  String? _failure;

  @override
  void dispose() {
    _name.dispose();
    _user.dispose();
    super.dispose();
  }

  String? get _nameErr => _tried ? displayNameError(_name.text) : null;
  String? get _userErr => _tried ? usernameError(_user.text) : null;

  Future<void> _save() async {
    final s = AppScope.of(context);
    setState(() {
      _tried = true;
      _failure = null;
    });
    if (displayNameError(_name.text) != null || usernameError(_user.text) != null) return;
    setState(() => _busy = true);
    try {
      final old = s.profile;
      await s.saveProfile(
        UserProfile(username: _user.text.trim(), displayName: _name.text.trim(), avatar: _avatar, created: old?.created ?? DateTime.now()),
      );
      if (!mounted) return;
      if (widget.editing) {
        Navigator.of(context).maybePop();
        s.showToast('Profile saved');
      }
    } catch (e) {
      debugPrint('ShowShelf: could not save profile: $e');
      if (mounted) setState(() => _failure = 'We could not save your profile. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: c.bg,
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, top + 16, 20, bottom + 32),
        children: [
          if (widget.editing)
            Align(
              alignment: Alignment.centerLeft,
              child: IconBtn(I.back, label: 'Back', plain: true, onTap: () => Navigator.of(context).maybePop()),
            ),
          const SizedBox(height: 8),
          Entrance(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                H1(widget.editing ? 'Edit profile' : 'Create your profile', size: 28),
                const SizedBox(height: 6),
                Text(
                  widget.editing ? 'Change your picture or how you appear.' : 'Pick a picture and choose how you appear in ShowShelf.',
                  style: ts(15, color: c.sub, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Center(
            child: AnimatedSwitcher(
              duration: ms(context, 250),
              transitionBuilder: (child, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: kSpring), child: FadeTransition(opacity: a, child: child)),
              child: ProfileAvatar(_avatar, key: ValueKey(_avatar), size: 104),
            ),
          ),
          const SizedBox(height: 22),
          Semantics(
            header: true,
            child: Text('Choose a picture', style: ts(17, w: FontWeight.w600, ls: -.01)),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              const gap = 12.0, cols = 4;
              final w = (box.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [for (var i = 0; i < avatarCount; i++) _Choice(index: i, size: w, selected: i == _avatar, onTap: () => setState(() => _avatar = i))],
              );
            },
          ),
          const SizedBox(height: 26),
          _LabeledField(
            label: 'Display name',
            controller: _name,
            error: _nameErr,
            help: 'Shown on Home and your profile.',
            action: TextInputAction.next,
            onChanged: () => setState(() {}),
            capitalization: TextCapitalization.words,
          ),
          const SizedBox(height: 16),
          _LabeledField(
            label: 'Username',
            controller: _user,
            error: _userErr,
            help: 'Lowercase letters, numbers, dots and underscores. 3 to 20 characters.',
            prefix: '@',
            action: TextInputAction.done,
            onSubmit: _save,
            onChanged: () => setState(() {}),
            formatters: [
              TextInputFormatter.withFunction((o, n) => n.copyWith(text: n.text.toLowerCase())),
              FilteringTextInputFormatter.deny(RegExp(r'\s')),
              LengthLimitingTextInputFormatter(20),
            ],
          ),
          if (_failure != null) ...[
            const SizedBox(height: 14),
            Text(_failure!, style: ts(14, color: const Color(0xFFFF8A80), height: 1.4)),
          ],
          const SizedBox(height: 24),
          SsButton(label: widget.editing ? 'Save changes' : 'Create profile', busy: _busy, onTap: _save),
        ],
      ),
    );
  }
}

/// One picture in the grid. The chosen one gets a lime ring and grows a little.
class _Choice extends StatelessWidget {
  const _Choice({required this.index, required this.size, required this.selected, required this.onTap});
  final int index;
  final double size;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Tap(
      label: 'Picture ${index + 1}${selected ? ', selected' : ''}',
      selected: selected,
      onTap: onTap,
      child: AnimatedContainer(
        duration: ms(context, 220),
        curve: kSpring,
        width: size,
        height: size,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * .28),
          border: Border.all(color: selected ? c.accentInk : Colors.transparent, width: 2.5),
        ),
        child: AnimatedScale(
          scale: selected ? 1 : .94,
          duration: ms(context, 220),
          curve: kSpring,
          child: ProfileAvatar(index, size: size - 11),
        ),
      ),
    );
  }
}

class _LabeledField extends StatefulWidget {
  const _LabeledField({
    required this.label,
    required this.controller,
    this.error,
    this.help,
    this.prefix,
    this.action,
    this.onSubmit,
    this.onChanged,
    this.formatters,
    this.capitalization = TextCapitalization.none,
  });
  final String label;
  final TextEditingController controller;
  final String? error, help, prefix;
  final TextInputAction? action;
  final VoidCallback? onSubmit, onChanged;
  final List<TextInputFormatter>? formatters;
  final TextCapitalization capitalization;

  @override
  State<_LabeledField> createState() => _LabeledFieldState();
}

class _LabeledFieldState extends State<_LabeledField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final f = _focus.hasFocus;
    final err = widget.error;
    const errColor = Color(0xFFFF8A80);
    final ring = err != null ? errColor : c.accentInk;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: ts(13, w: FontWeight.w600, color: c.sub)),
        const SizedBox(height: 6),
        AnimatedContainer(
          duration: ms(context, 250),
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: f || err != null ? ring : c.cardEdge),
            boxShadow: [BoxShadow(color: f ? ring.withValues(alpha: .22) : Colors.transparent, spreadRadius: 3)],
          ),
          child: Row(
            children: [
              if (widget.prefix != null) Padding(padding: const EdgeInsets.only(right: 4), child: Text(widget.prefix!, style: ts(16, color: c.sub))),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _focus,
                  textInputAction: widget.action,
                  textCapitalization: widget.capitalization,
                  autocorrect: false,
                  inputFormatters: widget.formatters,
                  onChanged: (_) => widget.onChanged?.call(),
                  onSubmitted: (_) => widget.onSubmit?.call(),
                  style: ts(16, color: c.text),
                  decoration: const InputDecoration.collapsed(hintText: ''),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(err ?? widget.help ?? '', style: ts(13, color: err != null ? errColor : c.sub, height: 1.35)),
        ),
      ],
    );
  }
}
