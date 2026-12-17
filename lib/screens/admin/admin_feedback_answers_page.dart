import 'package:flutter/material.dart';

import '../../services/feedback_store.dart';
import '../../widgets/feedback_form.dart';

class AdminFeedbackAnswersPage extends StatefulWidget {
  const AdminFeedbackAnswersPage({
    super.key,
    required this.questionId,
    required this.questionText,
    this.store = const FirebaseFeedbackStore(),
  });
  final String questionId, questionText;
  final FeedbackStore store;

  @override
  State<AdminFeedbackAnswersPage> createState() =>
      _AdminFeedbackAnswersPageState();
}

class _AdminFeedbackAnswersPageState extends State<AdminFeedbackAnswersPage> {
  static const _pageSize = 30;
  int _limit = _pageSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Responses', overflow: TextOverflow.ellipsis),
      ),
      body: SurveyList<SurveyReply>(
        key: ValueKey(_limit),
        open: () => widget.store
            .replies(widget.questionId, limit: _limit + 1)
            .map(
              (rows) =>
                  rows.where((r) => r.questionId == widget.questionId).toList(),
            ),
        header: Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(widget.questionText, style: theme.textTheme.titleLarge),
        ),
        empty: 'No responses yet.',
        item: (reply) {
          final role = switch (reply.role) {
            'artist' => 'Artist',
            'tourist' => 'Traveller',
            _ => 'Member',
          };
          final date = reply.createdAt;
          final name = reply.name.isEmpty ? role : '${reply.name} · $role';
          return Card(
            margin: const EdgeInsets.only(bottom: 14),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(
                    reply.comment.isEmpty
                        ? 'Comment unavailable'
                        : reply.comment,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 14,
                    runSpacing: 4,
                    children: [
                      Text(
                        reply.rating == null
                            ? 'No rating'
                            : '${reply.rating} out of 5',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      if (date != null)
                        Text(
                          MaterialLocalizations.of(
                            context,
                          ).formatMediumDate(date),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
        footer: (count) => count > _limit
            ? OutlinedButton(
                onPressed: () => setState(() => _limit += _pageSize),
                child: const Text('Show more'),
              )
            : const SizedBox.shrink(),
      ),
    );
  }
}
