import 'package:material_ui/material_ui.dart';

import '../profile.dart';
import '../theme.dart';
import '../ui/avatars.dart';
import '../ui/kit.dart';
import 'login.dart';

/// Create a profile after signing in, or edit it later: display name, username and avatar.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key, required this.store, required this.onSaved, this.initial});
  final ProfileStore store;
  final ValueChanged<Profile> onSaved;

  /// The current profile when editing; null when creating one.
  final Profile? initial;

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  late final _name = TextEditingController(text: widget.initial?.displayName ?? '');
  late final _user = TextEditingController(text: widget.initial?.username ?? '');
  late int _avatar = widget.initial?.avatar ?? 0;
  String? _nameErr, _userErr, _formErr;
  bool _busy = false;

  bool get _editing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {})); // live preview under the avatar
  }

  @override
  void dispose() {
    _name.dispose();
    _user.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text.trim();
    final user = _user.text.trim().toLowerCase();
    setState(() {
      _nameErr = displayNameError(name);
      _userErr = usernameError(user);
      _formErr = null;
    });
    if (_nameErr != null || _userErr != null) return;
    setState(() => _busy = true);
    final p = Profile(username: user, displayName: name, avatar: _avatar, joined: widget.initial?.joined);
    try {
      await widget.store.save(p, previous: widget.initial?.username);
      if (!mounted) return;
      widget.onSaved(p);
      if (_editing) Navigator.of(context).pop();
    } on UsernameTaken {
      if (mounted) setState(() => _userErr = 'That username is taken. Try another.');
    } catch (e) {
      debugPrint('ShowShelf: could not save profile: $e');
      if (mounted) setState(() => _formErr = 'Could not save your profile. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final shown = _name.text.trim();

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                if (_editing)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconBtn(I.x, label: 'Close', onTap: () => Navigator.of(context).pop()),
                  )
                else
                  const SizedBox(height: 44),
                const SizedBox(height: 8),
                Semantics(
                  header: true,
                  child: Text(
                    _editing ? 'Edit profile' : 'Create your profile',
                    style: ts(30, w: FontWeight.w700, ls: -.02, height: 1.15, color: c.text).copyWith(fontFamily: 'Poppins'),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _editing ? 'Change how you appear on ShowShelf.' : 'Pick an avatar and a name. You can change them any time.',
                  style: ts(15, color: c.sub, height: 1.4),
                ),
                const SizedBox(height: 24),
                Center(
                  child: Entrance(
                    key: ValueKey(_avatar),
                    fx: Fx.pop,
                    duration: 400,
                    child: ProfileAvatar(_avatar, size: 104),
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: Text(
                    shown.isEmpty ? 'Your name' : shown,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ts(18, w: FontWeight.w700, color: shown.isEmpty ? c.sub : c.text),
                  ),
                ),
                const SizedBox(height: 22),
                LabeledField(
                  label: 'Display name',
                  controller: _name,
                  error: _nameErr,
                  hints: const [AutofillHints.name],
                  action: TextInputAction.next,
                  help: 'How your name appears in the app.',
                  onChanged: () {
                    if (_nameErr != null) setState(() => _nameErr = null);
                  },
                ),
                const SizedBox(height: 14),
                LabeledField(
                  label: 'Username',
                  controller: _user,
                  error: _userErr,
                  hints: const [AutofillHints.newUsername],
                  action: TextInputAction.done,
                  help: '3 to 20 characters: letters, numbers and underscores.',
                  onSubmit: _save,
                  onChanged: () {
                    if (_userErr != null) setState(() => _userErr = null);
                  },
                ),
                const SizedBox(height: 24),
                Semantics(
                  header: true,
                  child: Text('Choose an avatar', style: ts(17, w: FontWeight.w600, ls: -.01)),
                ),
                const SizedBox(height: 12),
                GridView.count(
                  crossAxisCount: 4,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  children: [for (var i = 0; i < avatarCount; i++) _AvatarTile(index: i, selected: i == _avatar, onTap: () => setState(() => _avatar = i))],
                ),
                if (_formErr != null) ...[const SizedBox(height: 12), FormNote(_formErr!, error: true)],
                const SizedBox(height: 24),
                SsButton(label: _editing ? 'Save changes' : 'Continue', busy: _busy, onTap: _save),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One choice in the avatar grid: lime ring and a check when selected.
class _AvatarTile extends StatelessWidget {
  const _AvatarTile({required this.index, required this.selected, required this.onTap});
  final int index;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Tap(
      label: 'Avatar ${index + 1}',
      selected: selected,
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, box) {
          final s = box.maxWidth;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: ms(context, 250),
                curve: kEase, // no overshoot: the padding must never go negative
                padding: EdgeInsets.all(selected ? 4 : 0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(s * .26),
                  border: Border.all(color: selected ? c.accentInk : Colors.transparent, width: 2.5),
                ),
                child: ProfileAvatar(index, size: s - (selected ? 13 : 5)),
              ),
              if (selected)
                Positioned(
                  right: -4,
                  top: -4,
                  child: Entrance(
                    fx: Fx.pop,
                    duration: 400,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: c.accent, border: Border.all(color: c.bg, width: 2)),
                      alignment: Alignment.center,
                      child: Ic(I.check, size: 12, stroke: 3, color: c.onAccent),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
