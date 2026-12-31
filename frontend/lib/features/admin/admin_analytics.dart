import 'package:flutter/material.dart';
import 'admin_widgets.dart';

class AccountOverview extends StatelessWidget {
  const AccountOverview(this.data, {super.key});
  final Map data;

  @override
  Widget build(BuildContext context) {
    final accounts = data['accounts'] as Map;
    final roles = data['active_accounts_by_role'] as Map;
    final requests = data['requests'] as Map;
    final active = accounts['active'] as int? ?? 0;
    final pending = requests['pending'] as int? ?? 0;
    final published = requests['published'] as int? ?? 0;
    final replaced = requests['superseded'] as int? ?? 0;
    final rejected = requests['rejected'] as int? ?? 0;
    final approved = published + replaced;
    final reviewed = approved + rejected;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AdminEyebrow('Content review'),
              const SizedBox(height: 8),
              Text(switch (pending) {
                0 => 'All caught up',
                1 => '1 edit needs review',
                _ => '$pending edits need review',
              }, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(
                spacing: 22,
                runSpacing: 10,
                children: [
                  _Metric('Submitted', pending + reviewed),
                  _Metric('Approved', approved),
                  _Metric('Rejected', rejected),
                ],
              ),
              if (reviewed > 0) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: approved / reviewed,
                  color: adminGold(context),
                  minHeight: 6,
                ),
                const SizedBox(height: 8),
                Text(
                  '${(100 * approved / reviewed).round()}% of reviewed edits were approved.',
                ),
                Text(
                  '$published currently published · $replaced replaced by later edits',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AdminEyebrow('Accounts'),
              const SizedBox(height: 10),
              Wrap(
                spacing: 24,
                runSpacing: 10,
                children: [
                  _Metric('Active accounts', active),
                  _Metric('Active sessions', data['active_sessions']),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'A session means a device is signed in. One account can have several sessions.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Divider(height: 24),
              const AdminEyebrow('Active accounts by role'),
              for (final role in const {
                'user': 'Regular users',
                'tester': 'Testers',
                'content_admin': 'Content Admins',
                'admin': 'Main Admins',
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Row(
                    children: [
                      Expanded(flex: 3, child: Text(role.value)),
                      Expanded(
                        flex: 4,
                        child: LinearProgressIndicator(
                          value: active == 0
                              ? 0
                              : (roles[role.key] ?? 0) / active,
                          color: adminGold(context),
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      SizedBox(
                        width: 48,
                        child: Text(
                          '${roles[role.key] ?? 0}',
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdminCard(
          child: Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              _Metric('Suspended', accounts['suspended'] ?? 0),
              _Metric('Pending deletion', accounts['pending_deletion'] ?? 0),
              _Metric('Deleted', accounts['deleted'] ?? 0),
            ],
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label;
  final Object? value;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('${value ?? "—"}', style: Theme.of(context).textTheme.titleLarge),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class TrafficReport extends StatefulWidget {
  const TrafficReport(this.report, {super.key});
  final Map report;
  @override
  State<TrafficReport> createState() => _TrafficReportState();
}

class _TrafficReportState extends State<TrafficReport> {
  static const activity = {
    'people': 'Accounts that signed in',
    'signups': 'New accounts',
    'logins': 'Total sign-ins',
  };
  static const service = {
    'requests': 'Calls to the server',
    'slow': 'Slow replies',
    'errors': 'Server errors',
  };
  static const explanations = {
    'people':
        'Each account counts once per day, even if it signs in several times.',
    'signups':
        'Accounts created each day, including those awaiting email verification.',
    'logins': 'Every successful sign-in counts, including repeat sign-ins.',
    'requests':
        'The app contacts the server for actions such as sign-in and automatic updates. One person can generate many calls.',
    'slow': 'The server took at least one second to start replying.',
    'errors': 'The server reported a failure while handling a call.',
  };
  bool performance = false;
  String metric = 'people';
  int? selected;

  @override
  Widget build(BuildContext context) {
    final days = (widget.report['days'] as List).cast<Map>();
    if (days.isEmpty) return const Text('No activity recorded yet.');
    final index = selected ?? days.length - 1;
    final day = days[index];
    final values = days.map((d) => d[metric] as int?).toList();
    final metrics = performance ? service : activity;
    final recorded = values.whereType<int>().toList();
    final best = recorded.fold<int>(0, (a, b) => a > b ? a : b);
    final previous = index > 0 ? values[index - 1] : null;
    final current = values[index];
    final delta = current != null && previous != null
        ? current - previous
        : null;
    final peak = values.whereType<int>().fold<int>(1, (a, b) => a > b ? a : b);
    final requests = day['requests'] as int?;
    final locale = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final accent = adminGold(context);
    final source = switch (widget.report['source']) {
      'production' => 'Live app',
      'staging' => 'Staging',
      'local' => 'Local testing',
      _ => 'Other environment',
    };
    final date = locale.formatMediumDate(DateTime.parse(day['day']));
    final isToday = index == days.length - 1;
    final busiest = best > 0
        ? locale.formatMediumDate(
            DateTime.parse(days[values.indexOf(best)]['day']),
          )
        : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Sign-ins')),
                  ButtonSegment(value: true, label: Text('App speed')),
                ],
                selected: {performance},
                onSelectionChanged: (choice) => setState(() {
                  performance = choice.single;
                  metric = performance ? 'slow' : 'people';
                }),
              ),
              const SizedBox(height: 16),
              AdminEyebrow('$source · Last 7 days · IST'),
              DropdownButton<String>(
                isExpanded: true,
                value: metric,
                items: [
                  for (final m in metrics.entries)
                    DropdownMenuItem(value: m.key, child: Text(m.value)),
                ],
                onChanged: (v) => setState(() => metric = v!),
              ),
              Text(explanations[metric]!, style: theme.textTheme.bodySmall),
              const SizedBox(height: 8),
              if (recorded.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('No readings available yet.'),
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < days.length; i++)
                    Expanded(
                      child: Semantics(
                        selected: index == i,
                        button: true,
                        label:
                            "${days[i]['day']} · ${values[i] ?? 'No data'} ${metrics[metric]}",
                        child: InkWell(
                          onTap: () => setState(() => selected = i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 3,
                              vertical: 8,
                            ),
                            child: Column(
                              children: [
                                FittedBox(
                                  child: Text(
                                    '${values[i] ?? "—"}',
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                SizedBox(
                                  height: 104,
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 180,
                                      ),
                                      width: 24,
                                      height: (values[i] ?? 0) == 0
                                          ? 0
                                          : 3 + 101 * (values[i]! / peak),
                                      decoration: BoxDecoration(
                                        color: index == i
                                            ? accent
                                            : accent.withValues(alpha: 0.38),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  days[i]['day'].substring(8),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: index == i ? accent : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Text(
                'Tap a day for details. A dash means no data.',
                style: theme.textTheme.bodySmall,
              ),
              const Divider(height: 24),
              Text(
                isToday ? 'Today so far · $date' : date,
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                current == null
                    ? 'No reading for this day'
                    : '$current · ${metrics[metric]}',
                style: theme.textTheme.titleLarge,
              ),
              if (delta != null)
                Text(
                  delta == 0
                      ? 'Same count as the previous day'
                      : '${delta.abs()} ${delta > 0 ? "more" : "fewer"} than the previous day',
                ),
              if (isToday && delta != null)
                Text(
                  'Today is compared with the full previous day.',
                  style: theme.textTheme.bodySmall,
                ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 20,
                runSpacing: 10,
                children: [
                  for (final m in metrics.entries)
                    if (m.key != metric) _Metric(m.value, day[m.key]),
                  if (performance && requests != null && requests > 0)
                    _Metric(
                      'Average reply time',
                      '${(day["duration_ms"] / requests / 1000).toStringAsFixed(2)} s',
                    ),
                ],
              ),
            ],
          ),
        ),
        if (recorded.isNotEmpty) ...[
          const SizedBox(height: 12),
          AdminCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AdminEyebrow('Last 7 days · ${metrics[metric]}'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 20,
                  runSpacing: 12,
                  children: [
                    if (metric != 'people')
                      _Metric('Total', recorded.reduce((a, b) => a + b)),
                    _Metric(
                      'Daily average',
                      (recorded.reduce((a, b) => a + b) / recorded.length)
                          .toStringAsFixed(1),
                    ),
                    if (busiest != null)
                      _Metric('Highest day · $busiest', best),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Based on ${recorded.length} of 7 days with data, including partial days.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          performance
              ? 'Includes background updates. Admin screens and automatic health checks are excluded.'
              : 'People who stay signed in or read offline may use the app without signing in again.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
