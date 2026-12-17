import 'package:flutter/material.dart';

import '../../services/dashboard_counts.dart';

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key, this.read = readDashboardCount});

  final CountReader read;

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  late Future<DashboardCounts> _totals = _load();
  Future<DashboardCounts> _load() =>
      DashboardCounts.load(widget.read, DateTime.now());

  void _refresh() => setState(() {
    _totals = _load();
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FutureBuilder<DashboardCounts>(
      future: _totals,
      builder: (context, snapshot) {
        final busy = snapshot.connectionState != ConnectionState.done;
        final result = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Overview', overflow: TextOverflow.ellipsis),
            actions: [
              IconButton(
                tooltip: 'Refresh totals',
                onPressed: busy ? null : _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(18),
                  children: [
                    if (busy)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Loading totals',
                      )
                    else if (snapshot.hasError || result == null) ...[
                      const Text(
                        'Couldn’t load totals. Check your connection or admin access.',
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton(
                        onPressed: _refresh,
                        child: const Text('Retry'),
                      ),
                    ] else ...[
                      Text('Last 7 days', style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 4),
                      Text(
                        '168 hours before ${MaterialLocalizations.of(context).formatMediumDate(result.asOf)} '
                        'at ${TimeOfDay.fromDateTime(result.asOf).format(context)}. '
                        'Only records with a creation date are counted.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (result.empty)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text('No activity yet.'),
                        ),
                      const SizedBox(height: 14),
                      _Metrics(totals: result, recent: true),
                      const SizedBox(height: 24),
                      Text('All time', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 14),
                      _Metrics(totals: result, recent: false),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Metrics extends StatelessWidget {
  const _Metrics({required this.totals, required this.recent});
  final DashboardCounts totals;
  final bool recent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = recent ? colors.onPrimaryContainer : colors.onSurface;
    final large = MediaQuery.textScalerOf(context).scale(16) > 20;
    return LayoutBuilder(
      builder: (context, bounds) {
        final columns = large || bounds.maxWidth < 320
            ? 1
            : !recent && bounds.maxWidth >= 580
            ? 3
            : 2;
        final width = (bounds.maxWidth - (columns - 1) * 12) / columns;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final metric in DashboardMetric.values.where(
              (item) => item.recent == recent,
            ))
              SizedBox(
                width: width,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: recent ? colors.primaryContainer : colors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: MergeSemantics(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            metric.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: ink,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${totals[metric]}',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              color: ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
