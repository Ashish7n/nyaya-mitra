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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AdminCard(
          child: Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              _Metric('Active accounts', active),
              _Metric('Active sessions', data['active_sessions']),
              _Metric('Pending edits', requests['pending'] ?? 0),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              for (final key in ['published', 'rejected', 'superseded'])
                _Metric(requestStatusLabel(key), requests[key] ?? 0),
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
  static const metrics = {
    'requests': 'API requests',
    'logins': 'Sign-ins',
    'people': 'Unique sign-ins',
    'signups': 'New accounts',
    'errors': 'Server errors',
    'slow': 'Slow requests',
  };
  String metric = 'requests';
  int? selected;

  @override
  Widget build(BuildContext context) {
    final days = (widget.report['days'] as List).cast<Map>();
    if (days.isEmpty) return const Text('No activity recorded yet.');
    final index = selected ?? days.length - 1;
    final day = days[index];
    final values = days.map((d) => d[metric] as int?).toList();
    final peak = values.whereType<int>().fold<int>(1, (a, b) => a > b ? a : b);
    final requests = day['requests'] as int?;
    final locale = MaterialLocalizations.of(context);
    final theme = Theme.of(context);
    final accent = adminGold(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AdminEyebrow('Last 7 days · IST'),
              DropdownButton<String>(
                isExpanded: true,
                value: metric,
                items: [
                  for (final m in metrics.entries)
                    DropdownMenuItem(value: m.key, child: Text(m.value)),
                ],
                onChanged: (v) => setState(() => metric = v!),
              ),
              if (values.every((v) => v == null))
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Waiting for the first traffic report.'),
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
                                      height: values[i] == null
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
                'Source · ${widget.report["source"]} · — means no report',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                locale.formatMediumDate(DateTime.parse(day['day'])),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 20,
                runSpacing: 12,
                children: [
                  for (final m in metrics.entries) _Metric(m.value, day[m.key]),
                  _Metric(
                    'Avg. response',
                    requests == null || requests == 0
                        ? null
                        : '${(day["duration_ms"] / requests).round()} ms',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Tap a day for details. API totals include background sync and exclude admin screens and health checks. Slow requests take at least 1 second to send headers. Server errors are HTTP 5xx. Totals update about every 30 seconds. Refresh to check again.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
