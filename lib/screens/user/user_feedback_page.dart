import 'package:flutter/material.dart';

import '../../widgets/feedback_form.dart';

class UserFeedbackPage extends StatelessWidget {
  const UserFeedbackPage({super.key});

  @override
  Widget build(BuildContext context) => const FeedbackForm(role: 'tourist');
}
