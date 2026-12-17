import 'package:flutter/material.dart';

import '../services/feedback_store.dart';

/// A stable subscription per screen. Retry re-opens the stream without
/// rebuilding the parent or losing active draft comments and ratings.
class SurveyList<T> extends StatefulWidget {
  const SurveyList({
    super.key,
    required this.open,
    required this.empty,
    required this.item,
    this.header,
    this.footer,
  });

  final Stream<List<T>> Function() open;
  final String empty;
  final Widget Function(T item) item;
  final Widget? header;
  final Widget Function(int count)? footer;

  @override
  State<SurveyList<T>> createState() => _SurveyListState<T>();
}

class _SurveyListState<T> extends State<SurveyList<T>> {
  late Stream<List<T>> _stream = widget.open();

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: StreamBuilder<List<T>>(
          stream: _stream,
          builder: (context, snapshot) {
            final rows = snapshot.data ?? <T>[];
            final busy = snapshot.connectionState == ConnectionState.waiting;
            if (busy || snapshot.hasError || rows.isEmpty) {
              return ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  if (widget.header != null) widget.header!,
                  if (busy)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Loading feedback',
                    )
                  else if (snapshot.hasError) ...[
                    const Text(
                      'Can’t load feedback. Check your connection and try again.',
                    ),
                    OutlinedButton(
                      onPressed: () => setState(() => _stream = widget.open()),
                      child: const Text('Retry'),
                    ),
                  ] else
                    Text(widget.empty),
                ],
              );
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
              itemCount: rows.length + 2,
              itemBuilder: (context, index) {
                if (index == 0) return widget.header ?? const SizedBox.shrink();
                if (index > rows.length) {
                  return widget.footer?.call(rows.length) ??
                      const SizedBox.shrink();
                }
                return widget.item(rows[index - 1]);
              },
            );
          },
        ),
      ),
    ),
  );
}

class FeedbackForm extends StatefulWidget {
  const FeedbackForm({
    super.key,
    required this.role,
    this.store = const FirebaseFeedbackStore(),
  });
  final String role;
  final FeedbackStore store;

  @override
  State<FeedbackForm> createState() => _FeedbackFormState();
}

class _Draft {
  int rating = 0;
  String comment = '';
  bool sending = false;
  bool sent = false;
  String? message;
}

class _FeedbackFormState extends State<FeedbackForm> {
  late final String? _uid = widget.store.currentUid;
  final _drafts = <(String, String), _Draft>{};

  Future<void> _send(SurveyQuestion question, _Draft draft) async {
    if (draft.sending || draft.sent) return;
    final validation = SurveyReply.validate(draft.rating, draft.comment);
    if (validation != null) {
      setState(() => draft.message = validation);
      return;
    }
    final uid = _uid;
    if (uid == null || uid != widget.store.currentUid) {
      setState(() => draft.message = 'Sign in again to send feedback.');
      return;
    }
    setState(() {
      draft.sending = true;
      draft.message = null;
    });
    try {
      await widget.store.submit(
        uid: uid,
        role: widget.role,
        question: question,
        rating: draft.rating,
        comment: draft.comment.trim(),
      );
      if (!mounted || uid != widget.store.currentUid) return;
      setState(() => draft.sent = true);
    } on QuestionUnavailable {
      if (mounted) {
        setState(() => draft.message = 'This question is no longer available.');
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => draft.message =
              'Could not send. Your answer is still here. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => draft.sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Feedback', overflow: TextOverflow.ellipsis),
    ),
    body: _uid == null || _uid != widget.store.currentUid
        ? const Center(child: Text('Sign in to send feedback.'))
        : SurveyList<SurveyQuestion>(
            open: () => widget.store.questions(activeOnly: true),
            empty: 'No questions are open right now.',
            item: (question) {
              if (!question.available) return const SizedBox.shrink();
              final key = (question.id, question.text);
              final draft = _drafts.putIfAbsent(key, _Draft.new);
              final theme = Theme.of(context);
              return Card(
                key: ValueKey(key),
                margin: const EdgeInsets.only(bottom: 16),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(question.text, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 12),
                      if (draft.sent)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            'Thanks, your feedback was sent.',
                            style: TextStyle(color: theme.colorScheme.primary),
                          ),
                        )
                      else ...[
                        Text(
                          draft.rating == 0
                              ? 'Your rating'
                              : 'Rating: ${draft.rating} out of 5',
                        ),
                        Wrap(
                          children: [
                            for (int i = 1; i <= 5; i++)
                              Semantics(
                                selected: draft.rating == i,
                                child: IconButton(
                                  tooltip: 'Rate $i out of 5',
                                  onPressed: draft.sending
                                      ? null
                                      : () => setState(() {
                                          draft.rating = i;
                                          draft.message = null;
                                        }),
                                  color: theme.colorScheme.primary,
                                  icon: Icon(
                                    i <= draft.rating
                                        ? Icons.star_rounded
                                        : Icons.star_border_rounded,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          enabled: !draft.sending,
                          initialValue: draft.comment,
                          maxLines: 3,
                          maxLength: 1000,
                          decoration: const InputDecoration(
                            labelText: 'Your comment',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) => draft.comment = value,
                        ),
                        if (draft.message != null)
                          Semantics(
                            liveRegion: true,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                draft.message!,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            ),
                          ),
                        FilledButton(
                          onPressed: draft.sending
                              ? null
                              : () => _send(question, draft),
                          child: Text(
                            draft.sending ? 'Sending…' : 'Send feedback',
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
  );
}
