import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/providers/core_providers.dart';
import '../../core/network/api_client.dart';
import 'admin_repository.dart';
import 'admin_widgets.dart';

const channelUrl = 'https://www.youtube.com/@telugudigi9';

final sectionVideosProvider = StreamProvider.autoDispose<Map<String, Map>>((
  ref,
) async* {
  final api = ref.watch(apiClientProvider);
  final storage = ref.watch(localStorageServiceProvider);
  final key = 'section_videos_v1:${api.config.baseUrl}';
  final stop = Completer<void>();
  ref.onDispose(stop.complete);
  List rows = [];
  Map<String, Map> available() => {
    for (final row in rows)
      if (DateTime.parse(row['expires']).isAfter(DateTime.now()))
        '${row['act']}:${row['section']}': row,
  };
  try {
    rows = jsonDecode(await storage.getString(key) ?? '[]');
    yield available();
  } catch (_) {
    rows = [];
  }
  while (!stop.isCompleted) {
    try {
      final response = await api.get<List>(
        '/api/v1/videos',
        fromJson: (json) => json as List,
      );
      if (stop.isCompleted) return;
      rows = response;
      await storage.setString(key, jsonEncode(available().values.toList()));
    } on Exception {
      // Offline readers keep the last valid assignments until they expire.
    }
    if (stop.isCompleted) return;
    yield available();
    await stop.future.timeout(const Duration(minutes: 2), onTimeout: () {});
  }
});

Future<void> recordVideoTap(ApiClient api, Map<String, dynamic> data) async {
  final random = Random.secure();
  data['id'] = List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  try {
    await api.post<dynamic>(
      '/api/v1/videos/taps',
      body: data,
      fromJson: (json) => json,
    );
  } on Exception {
    // Opening YouTube takes priority over analytics.
  }
}

class SectionVideoCard extends ConsumerWidget {
  const SectionVideoCard({
    super.key,
    required this.act,
    required this.number,
    required this.canEdit,
  });
  final String act, number;
  final bool canEdit;

  Future<void> open(
    BuildContext context,
    ApiClient api,
    Map? item,
    String target,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final url = Uri.parse(
      target == 'video'
          ? 'https://www.youtube.com/watch?v=${item!['video']}'
          : channelUrl,
    );
    try {
      if ((await Connectivity().checkConnectivity()).contains(
        ConnectivityResult.none,
      )) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Connect to the internet to watch on YouTube.'),
          ),
        );
        return;
      }
      final opened =
          await launchUrl(url, mode: LaunchMode.externalApplication) ||
          await launchUrl(url, mode: LaunchMode.platformDefault);
      if (opened) {
        unawaited(
          recordVideoTap(api, {
            'act': act,
            'section': number,
            'target': target,
            'video': item?['video'],
          }),
        );
        return;
      }
    } on Exception {
      // Some devices have no handler for external links.
    }
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Could not open YouTube. Check your connection and try again.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiClientProvider);
    final item = ref
        .watch(sectionVideosProvider)
        .value?['$act:${number.toUpperCase()}'];
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (item == null)
            TextButton.icon(
              onPressed: () => open(context, api, null, 'channel'),
              icon: const Icon(Icons.play_circle_fill, color: Colors.red),
              label: const Text('Explore @telugudigi9 on YouTube ↗'),
            )
          else ...[
            InkWell(
              onTap: () => open(context, api, item, 'video'),
              child: VideoPreview(item),
            ),
            TextButton.icon(
              onPressed: () => open(context, api, item, 'more'),
              icon: const Icon(Icons.open_in_new, size: 16),
              label: const Text('More videos'),
            ),
          ],
          if (canEdit)
            OutlinedButton.icon(
              icon: const Icon(Icons.video_settings),
              label: const Text('Manage videos'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => VideoEditor(act: act, number: number),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class VideoPreview extends StatelessWidget {
  const VideoPreview(this.item, {super.key});
  final Map item;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                'https://i.ytimg.com/vi/${item['video']}/mqdefault.jpg',
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: Color(0xff152339)),
              ),
              const Center(
                child: Icon(
                  Icons.play_circle_fill,
                  size: 54,
                  color: Colors.white,
                  shadows: [Shadow(blurRadius: 10)],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      Text(item['title'], style: Theme.of(context).textTheme.titleMedium),
      const Text('@telugudigi9 · YouTube'),
    ],
  );
}

class VideoEditor extends ConsumerStatefulWidget {
  const VideoEditor({super.key, required this.act, required this.number});
  final String act, number;
  @override
  ConsumerState<VideoEditor> createState() => _VideoEditorState();
}

class _VideoEditorState extends ConsumerState<VideoEditor> {
  late final sections = TextEditingController(text: widget.number);
  final link = TextEditingController();
  bool remove = false, replace = false, busy = false;
  String? error;
  Map? preview;

  @override
  void dispose() {
    sections.dispose();
    link.dispose();
    super.dispose();
  }

  void reset() {
    preview = null;
    error = null;
  }

  Future<void> submit() async {
    final publishing = preview != null;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await ref
          .read(adminRepositoryProvider)
          .post(publishing ? 'videos/publish' : 'videos/preview', {
            'act': widget.act,
            'sections': sections.text.trim(),
            'link': remove ? '' : link.text.trim(),
            'remove': remove,
            'replace': replace,
            if (publishing) 'versions': preview!['versions'],
          });
      if (!mounted) return;
      if (publishing) {
        ref.invalidate(sectionVideosProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sections updated: ${result["changed"]}')),
        );
        Navigator.pop(context);
      } else {
        preview = result;
      }
    } catch (e) {
      preview = null;
      error = adminError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = preview;
    final changed = plan == null
        ? 0
        : plan['add'].length + plan['replace'].length + plan['remove'].length;
    return AdminScaffold(
      appBar: AppBar(title: const Text('Manage videos')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          AdminEyebrow('${widget.act.toUpperCase()} · English and Telugu'),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Assign video')),
              ButtonSegment(value: true, label: Text('Remove')),
            ],
            selected: {remove},
            showSelectedIcon: false,
            onSelectionChanged: busy
                ? null
                : (values) => setState(() {
                    remove = values.single;
                    replace = false;
                    reset();
                  }),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: sections,
            enabled: !busy,
            onChanged: (_) => setState(reset),
            decoration: const InputDecoration(
              labelText: 'Sections',
              helperText: 'Enter numbers or ranges, e.g. 1, 3–5, 8',
            ),
          ),
          const SizedBox(height: 16),
          if (!remove) ...[
            TextField(
              controller: link,
              enabled: !busy,
              keyboardType: TextInputType.url,
              onChanged: (_) => setState(reset),
              decoration: const InputDecoration(
                labelText: '@telugudigi9 video link',
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Replace existing videos'),
              value: replace,
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      replace = v!;
                      reset();
                    }),
            ),
          ] else
            const Text('Readers will see the channel card for these sections.'),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (plan != null)
            AdminCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!remove) VideoPreview(plan),
                  for (final entry in const {
                    'add': 'Add',
                    'replace': 'Replace',
                    'skip': 'Keep unchanged',
                    'remove': 'Remove',
                  }.entries)
                    if (plan[entry.key].isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          '${entry.value} (${plan[entry.key].length}) · ${plan[entry.key].join(", ")}',
                        ),
                      ),
                ],
              ),
            ),
          const SizedBox(height: 14),
          if (busy)
            const LinearProgressIndicator()
          else
            FilledButton(
              onPressed: plan != null && changed == 0 ? null : submit,
              child: Text(
                plan == null
                    ? 'Preview changes'
                    : changed == 0
                    ? 'No changes'
                    : remove
                    ? 'Remove from $changed sections'
                    : 'Publish to $changed sections',
              ),
            ),
        ],
      ),
    );
  }
}
