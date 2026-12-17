import 'package:flutter/material.dart';

import '../../services/feedback_store.dart';
import '../../widgets/feedback_form.dart';
import 'admin_feedback_answers_page.dart';

class AdminFeedbackQuestionsPage extends StatefulWidget {
  const AdminFeedbackQuestionsPage({
    super.key,
    this.store = const FirebaseFeedbackStore(),
  });
  final FeedbackStore store;

  @override
  State<AdminFeedbackQuestionsPage> createState() =>
      _AdminFeedbackQuestionsPageState();
}

class _AdminFeedbackQuestionsPageState
    extends State<AdminFeedbackQuestionsPage> {
  final _updating = <String>{};
  final _errors = <String>{};

  Future<void> _change(SurveyQuestion question, bool active) async {
    if (_updating.contains(question.id)) return;
    setState(() {
      _updating.add(question.id);
      _errors.remove(question.id);
    });
    try {
      await widget.store.setActive(question.id, active);
    } catch (_) {
      if (mounted) setState(() => _errors.add(question.id));
    } finally {
      if (mounted) setState(() => _updating.remove(question.id));
    }
  }

  Future<void> _add() async {
    final created = await showDialog<bool>(
      context: context,
      builder: (_) => _AddQuestion(store: widget.store),
    );
    if (mounted && created == true) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Question added.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Questions', overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          tooltip: 'Add question',
          icon: const Icon(Icons.add),
          onPressed: _add,
        ),
      ],
    ),
    body: SurveyList<SurveyQuestion>(
      open: () => widget.store.questions(activeOnly: false),
      empty: 'No questions yet. Tap + to add one.',
      item: (question) {
        final title = question.text.isEmpty
            ? 'Question unavailable'
            : question.text;
        return Card(
          margin: const EdgeInsets.only(bottom: 14),
          key: ValueKey(question.id),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: question.active,
                  onChanged:
                      _updating.contains(question.id) ||
                          (question.text.isEmpty && !question.active)
                      ? null
                      : (active) => _change(question, active),
                  title: Text(question.active ? 'Accepting answers' : 'Paused'),
                ),
                if (_errors.contains(question.id))
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      'Status didn’t change. Try again.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AdminFeedbackAnswersPage(
                        questionId: question.id,
                        questionText: title,
                        store: widget.store,
                      ),
                    ),
                  ),
                  child: const Text('View responses'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _AddQuestion extends StatefulWidget {
  const _AddQuestion({required this.store});
  final FeedbackStore store;
  @override
  State<_AddQuestion> createState() => _AddQuestionState();
}

class _AddQuestionState extends State<_AddQuestion> {
  final _form = GlobalKey<FormState>();
  String _draft = '';
  bool _busy = false;
  bool _failed = false;

  Future<void> _save() async {
    if (_busy || _form.currentState?.validate() != true) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await widget.store.addQuestion(_draft.trim());
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('New question'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            autofocus: true,
            enabled: !_busy,
            maxLength: 240,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Question',
              errorMaxLines: 3,
            ),
            validator: SurveyQuestion.validate,
            onChanged: (value) => _draft = value,
          ),
          if (_failed)
            Semantics(
              liveRegion: true,
              child: Text(
                'Couldn’t add the question. Try again.',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: Text(_busy ? 'Adding…' : 'Add'),
      ),
    ],
  );
}
