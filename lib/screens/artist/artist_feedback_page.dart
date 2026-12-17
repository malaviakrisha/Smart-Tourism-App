import 'package:flutter/material.dart';

import '../../widgets/feedback_form.dart';

class ArtistFeedbackPage extends StatelessWidget {
  const ArtistFeedbackPage({super.key});

  @override
  Widget build(BuildContext context) => const FeedbackForm(role: 'artist');
}
