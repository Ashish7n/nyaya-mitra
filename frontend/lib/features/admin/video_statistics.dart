import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'admin_repository.dart';
import 'admin_widgets.dart';

class VideoStatistics extends ConsumerStatefulWidget {
  const VideoStatistics({super.key});
  @override
  ConsumerState<VideoStatistics> createState() => _VideoStatisticsState();
}

class _VideoStatisticsState extends ConsumerState<VideoStatistics> {
  late Future<dynamic> report = load();
  bool weekly = false;
  Future<dynamic> load() =>
      ref.read(adminRepositoryProvider).get('videos/analytics');

  @override
  Widget build(BuildContext context) => AdminScaffold(
    appBar: AppBar(
      title: const Text('YouTube statistics'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: () => setState(() => report = load()),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder<dynamic>(
      future: report,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return AdminMessage(
            title: 'Unable to load statistics',
            message: adminError(snapshot.error!),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = snapshot.data as Map;
        final totals = data['totals'];
        final counts = Map<String, int>.from(data[weekly ? 'weekly' : 'daily']);
        final peak = counts.values.fold<int>(
          1,
          (best, value) => value > best ? value : best,
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AdminEyebrow('${data["source"]} · YouTube taps · IST'),
            const Text(
              'Taps that opened YouTube. Check YouTube Studio for views and watch time.',
            ),
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('7 days')),
                ButtonSegment(value: true, label: Text('8 weeks')),
              ],
              selected: {weekly},
              onSelectionChanged: (choice) =>
                  setState(() => weekly = choice.single),
            ),
            const SizedBox(height: 10),
            AdminCard(
              child: Column(
                children: [
                  if (weekly) const Text('Weeks beginning Monday'),
                  for (final row in counts.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 110,
                            child: Text(
                              MaterialLocalizations.of(
                                context,
                              ).formatMediumDate(DateTime.parse(row.key)),
                            ),
                          ),
                          Expanded(
                            child: LinearProgressIndicator(
                              value: row.value / peak,
                              color: adminGold(context),
                              minHeight: 8,
                            ),
                          ),
                          SizedBox(
                            width: 46,
                            child: Text(
                              '${row.value}',
                              textAlign: TextAlign.end,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const AdminEyebrow('Last 8 weeks including this week'),
            for (final metric in const {
              'video': 'Video taps',
              'more': 'More videos taps',
              'channel': 'Channel card taps',
            }.entries)
              ListTile(
                title: Text(metric.value),
                trailing: Text('${totals[metric.key]}'),
              ),
            ExpansionTile(
              title: const Text('Most tapped sections'),
              children: [
                if (data['sections'].isEmpty) const Text('No video taps yet.'),
                for (final pair in data['sections'])
                  ListTile(title: Text(pair[0]), trailing: Text('${pair[1]}')),
              ],
            ),
            ExpansionTile(
              title: const Text('Taps per video'),
              children: [
                if (data['videos'].isEmpty) const Text('No videos yet.'),
                for (final item in data['videos'])
                  ListTile(
                    title: Text(item['title']),
                    trailing: Text('${item["taps"]}'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            const AdminEyebrow('Video coverage today'),
            for (final entry in (data['coverage'] as Map).entries)
              _Coverage(
                entry.key,
                entry.value['total'],
                entry.value['missing'],
              ),
          ],
        );
      },
    ),
  );
}

class _Coverage extends StatelessWidget {
  const _Coverage(this.act, this.total, this.missing);
  final String act;
  final int total;
  final List missing;
  @override
  Widget build(BuildContext context) {
    final assigned = total - missing.length;
    return ExpansionTile(
      title: Text(
        '${act.toUpperCase()} · $assigned of $total (${(100 * assigned / total).round()}%)',
      ),
      subtitle: Text('${missing.length} sections need videos'),
      children: [if (missing.isNotEmpty) SelectableText(missing.join(', '))],
    );
  }
}
