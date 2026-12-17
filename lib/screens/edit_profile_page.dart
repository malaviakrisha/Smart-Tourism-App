import 'package:flutter/material.dart';

import '../services/profile_store.dart';

class EditProfilePage extends StatefulWidget {
  const EditProfilePage({
    super.key,
    required this.initial,
    required this.store,
  });

  final AccountProfile initial;
  final ProfileStore store;

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial.name);
  late final _phone = TextEditingController(text: widget.initial.phone);

  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy || _form.currentState?.validate() != true) return;
    final updated = widget.initial.edited(name: _name.text, phone: _phone.text);
    if (widget.store.currentUid != updated.uid) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await widget.store.save(updated);
      if (!mounted ||
          widget.store.currentUid != updated.uid ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      Navigator.pop(context, updated);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _failed = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Edit profile', overflow: TextOverflow.ellipsis),
    ),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                TextFormField(
                  controller: _name,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Full name',
                    errorMaxLines: 3,
                  ),
                  autofillHints: const [AutofillHints.name],
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: AccountProfile.validateName,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _phone,
                  enabled: !_busy,
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  decoration: const InputDecoration(
                    labelText: 'Phone (optional)',
                    errorMaxLines: 4,
                  ),
                  validator: AccountProfile.validatePhone,
                  onFieldSubmitted: (_) => _save(),
                ),
                const SizedBox(height: 22),
                if (_failed)
                  Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Your changes weren’t saved. Check your connection and try again.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: Text(
                    _busy
                        ? 'Saving…'
                        : _failed
                        ? 'Retry save'
                        : 'Save changes',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
