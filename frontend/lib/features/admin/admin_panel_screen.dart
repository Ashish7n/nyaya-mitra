import 'dart:async';
import 'admin_analytics.dart';
import 'video_statistics.dart';
import '../../core/utils/section_heading.dart';
import '../sections/widgets/section_text_view.dart';
import 'request_diff.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../account/providers/account_provider.dart';
import '../sections/services/approved_content.dart';
import 'admin_repository.dart';
import 'admin_widgets.dart';

const accessLabels = {
  'admin': 'Main Admin',
  'content_admin': 'Content Admin',
  'tester': 'Test account',
  'user': 'Regular user',
};

class AdminPanelScreen extends ConsumerStatefulWidget {
  const AdminPanelScreen({super.key});
  @override
  ConsumerState<AdminPanelScreen> createState() => _PanelState();
}

class _PanelState extends ConsumerState<AdminPanelScreen> {
  final search = TextEditingController();
  Timer? debounce;
  bool get paged => page == 'accounts' || page == 'requests';

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  void searchChanged(String value) {
    debounce?.cancel();
    setState(() {
      generation++;
      offset = 0;
      loading = true;
    });
    debounce = Timer(const Duration(milliseconds: 350), load);
  }

  String filter = 'All';
  String page = 'requests';
  int offset = 0, generation = 0;
  bool loading = true;
  dynamic data;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    debounce?.cancel();
    final request = ++generation;
    setState(() {
      loading = true;
      error = null;
      data = null;
    });
    try {
      final api = ref.read(adminRepositoryProvider);
      final result = page == 'accounts' && search.text.trim().isNotEmpty
          ? await api.post('accounts/search', {
              'query': search.text.trim(),
              'offset': offset,
            })
          : await api.get(paged ? '$page?offset=$offset' : page);
      if (mounted && request == generation) setState(() => data = result);
    } catch (e) {
      if (mounted && request == generation) {
        setState(() => error = adminError(e));
      }
    }
    if (mounted && request == generation) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final role = ref.watch(accountControllerProvider).profile?.role;
    final main = role == 'admin';
    if (!main && role != 'content_admin') {
      return AdminScaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Administrator access required.')),
      );
    }
    return AdminScaffold(
      appBar: AppBar(
        title: Text(main ? 'Main Admin' : 'Content Admin'),
        actions: [
          if (main)
            IconButton(
              tooltip: 'YouTube statistics',
              icon: const Icon(Icons.video_library_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const VideoStatistics(),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: loading ? null : load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: AdminHeading(
                title: page == 'requests'
                    ? (main ? 'Review requests' : 'My requests')
                    : page == 'stats'
                    ? 'Overview'
                    : page == 'traffic'
                    ? 'Daily activity'
                    : 'Manage accounts',
                subtitle: page == 'requests'
                    ? (main
                          ? 'Thoughtful changes. Carefully reviewed.'
                          : 'Track the changes you have proposed.')
                    : null,
              ),
            ),
          ),
          if (main)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      for (final tab in [
                        ('requests', 'Edits'),
                        ('stats', 'Statistics'),
                        ('accounts', 'Accounts'),
                        ('traffic', 'Activity'),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: TextButton(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              minimumSize: const Size(48, 40),
                              backgroundColor: page == tab.$1
                                  ? Theme.of(context).colorScheme.surface
                                  : null,
                              foregroundColor: page == tab.$1
                                  ? adminGold(context)
                                  : Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            onPressed: () {
                              page = tab.$1;
                              offset = 0;
                              load();
                            },
                            child: Text(tab.$2),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          if (page == 'accounts')
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
              child: TextField(
                controller: search,
                onChanged: searchChanged,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => load(),
                maxLength: 255,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  hintText: 'Name, email or NM ID',
                  counterText: '',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            search.clear();
                            searchChanged('');
                          },
                        ),
                ),
              ),
            ),
          if (page == 'requests')
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Row(
                children: [
                  for (final value in [
                    'All',
                    'pending',
                    'published',
                    'rejected',
                    'superseded',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        selectedColor: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerHighest,
                        backgroundColor: Theme.of(context).colorScheme.surface,
                        side: BorderSide(
                          color: filter == value
                              ? adminGold(context)
                              : Theme.of(context).colorScheme.outline,
                        ),
                        shape: const StadiumBorder(),
                        label: Text(requestStatusLabel(value)),
                        selected: filter == value,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => filter = value),
                        labelStyle: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: filter == value
                                  ? adminGold(context)
                                  : null,
                            ),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                ? AdminMessage(
                    title: 'Unable to load records',
                    message: error!,
                    action: OutlinedButton(
                      onPressed: load,
                      child: const Text('Retry'),
                    ),
                  )
                : page == 'stats'
                ? AccountOverview(data)
                : page == 'traffic'
                ? TrafficReport(data)
                : rows(),
          ),
          if (!loading &&
              error == null &&
              paged &&
              (offset > 0 || (data as List).length == 50))
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton(
                  onPressed: offset == 0
                      ? null
                      : () {
                          offset -= 50;
                          load();
                        },
                  child: const Text('Previous'),
                ),
                Text('Page ${offset ~/ 50 + 1}'),
                TextButton(
                  onPressed: (data as List).length < 50
                      ? null
                      : () {
                          offset += 50;
                          load();
                        },
                  child: const Text('Next'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget rows() {
    final items = (data as List)
        .where(
          (row) =>
              page != 'requests' || filter == 'All' || row['status'] == filter,
        )
        .toList();
    if (items.isEmpty && page == 'accounts' && search.text.trim().isNotEmpty) {
      return AdminMessage(
        title: 'No matching accounts',
        message: offset > 0
            ? 'Try the previous page.'
            : 'Try another name, email or account ID.',
      );
    }
    if (items.isEmpty) {
      return AdminMessage(
        title: filter == 'All' || page != 'requests'
            ? 'No records yet.'
            : 'No matches on this page',
        message: page == 'requests'
            ? 'Open a section and tap Edit to send a request.'
            : 'Try the previous page.',
      );
    }

    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) {
        final row = Map<String, dynamic>.from(items[i]);
        final account = page == 'accounts';

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: AdminCard(
            onTap:
                account &&
                    (row['is_self'] == true || row['status'] == 'deleted')
                ? null
                : () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => account
                            ? AccountActionScreen(account: row)
                            : RequestReviewScreen(request: row),
                      ),
                    );
                    if (mounted) load();
                  },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (account) ...[
                  Text(
                    '${row['display_name']} (${row['id']})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${row['email']}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${accessLabels[row['access'] ?? row['role']] ?? row['role']} / ${row['status']}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ] else ...[
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AdminEyebrow(
                        '${row['act']} · Section ${row['section_number']}',
                      ),
                      RequestStatusBadge(row['status']),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    row['document']['heading'],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if ((row['reason'] ?? '').toString().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      row['reason'],
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(),
                  ),
                  if (ref.read(accountControllerProvider).profile?.role ==
                      'admin')
                    Text(
                      '${row['author_name']} · ${row['author']}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  Text(
                    row['language'] == 'te' ? 'Telugu' : 'English',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  _RequestedAt(row['created_at']),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class RequestReviewScreen extends ConsumerStatefulWidget {
  const RequestReviewScreen({super.key, required this.request});
  final Map<String, dynamic> request;
  @override
  ConsumerState<RequestReviewScreen> createState() => _ReviewState();
}

class _ReviewState extends ConsumerState<RequestReviewScreen> {
  final note = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  Future<void> decide(String action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(adminRepositoryProvider).post(
        'requests/${widget.request['id']}/review',
        {'action': action, 'note': note.text.trim()},
      );
      if (action == 'approve') await ref.read(approvedContentProvider).sync();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = adminError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = widget.request;
    final role = ref.watch(accountControllerProvider).profile?.role;
    if (role != 'admin' && role != 'content_admin') {
      return AdminScaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Administrator access required.')),
      );
    }
    final before = row['before'] as Map;
    final after = row['document'] as Map;
    return AdminScaffold(
      appBar: AppBar(
        title: Text('Request #${row['id']}'),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.visibility_outlined),
            label: const Text('Preview'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => _SectionPreview(row)),
            ),
          ),
        ],
      ),
      bottomNavigationBar: role == 'admin' && row['status'] == 'pending'
          ? AdminFooter(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    onPressed: busy ? null : () => decide('approve'),
                    child: const Text('Approve and publish'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: busy ? null : () => decide('reject'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: adminDanger(context),
                    ),
                    child: const Text('Reject'),
                  ),
                  if (busy) const LinearProgressIndicator(),
                ],
              ),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          AdminEyebrow(
            '${row['act']} · Section ${row['section_number']} · ${row['language'] == 'te' ? 'Telugu' : 'English'}',
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: RequestStatusBadge(row['status']),
          ),
          const SizedBox(height: 20),
          AdminCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${row['author_name'] ?? 'Contributor'} (${row['author'] ?? ''})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                _RequestedAt(row['created_at']),
                const SizedBox(height: 16),
                Text('Reason', style: Theme.of(context).textTheme.labelLarge),
                const SizedBox(height: 6),
                Text('${row['reason'] ?? ''}'),
              ],
            ),
          ),
          if ((row['review_note'] ?? '').isNotEmpty) ...[
            const SizedBox(height: 16),
            AdminNotice('Review note: ${row['review_note']}'),
          ],
          const SizedBox(height: 24),
          RequestDiff(before: before, after: after),
          if (error != null) ...[
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 12),
          ],
          if (role == 'admin' && row['status'] == 'pending')
            TextField(
              controller: note,
              enabled: !busy,
              maxLength: 2000,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Review note',
                hintText: 'Add feedback for the contributor',
              ),
            ),
        ],
      ),
    );
  }
}

class AccountActionScreen extends ConsumerStatefulWidget {
  const AccountActionScreen({super.key, required this.account});
  final Map<String, dynamic> account;
  @override
  ConsumerState<AccountActionScreen> createState() => _ActionState();
}

class _ActionState extends ConsumerState<AccountActionScreen> {
  final confirmation = TextEditingController(),
      reason = TextEditingController();
  final form = GlobalKey<FormState>();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    confirmation.dispose();
    reason.dispose();
    super.dispose();
  }

  String? selected;
  Future<void> apply(String action) async {
    final access = accessLabels[action];
    final label = access != null
        ? 'Assign $access'
        : action == 'delete'
        ? 'Delete account'
        : 'Suspend account';
    if (!form.currentState!.validate()) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$label ${widget.account['id']}?'),
        content: Text(
          access != null
              ? 'This assigns a new account ID and signs the user out on all devices.'
              : action == 'delete'
              ? 'This permanently deletes the account and revokes its sessions.'
              : 'This suspends the account and revokes its sessions.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await ref
          .read(adminRepositoryProvider)
          .post('accounts/${widget.account['id']}', {
            'action': action,
            'account_key': widget.account['account_key'],
            'confirmation': confirmation.text.trim(),
            'reason': reason.text.trim(),
          });
      if (mounted && access != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$access assigned · ${result['id']}')),
        );
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = adminError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final main = ref.watch(accountControllerProvider).profile?.role == 'admin';
    if (!main) {
      return AdminScaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Main Admin access required.')),
      );
    }
    return AdminScaffold(
      appBar: AppBar(title: const Text('Manage account')),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            AdminCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${widget.account['display_name']}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${widget.account['id']} · ${widget.account['status']}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${widget.account['email']}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const AdminNotice(
              'These actions require signing in within the last 5 minutes. If requested, return to Profile, sign out and sign in again.',
            ),
            if (widget.account['status'] == 'active' &&
                widget.account['account_key'] != null) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Change access'),
                items: [
                  for (final entry in accessLabels.entries)
                    if (entry.key != widget.account['access'])
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => selected = value),
              ),
              const SizedBox(height: 12),
              const AdminNotice(
                'Changing access assigns a new public ID and signs out this account’s sessions.',
              ),
            ],
            const SizedBox(height: 20),
            TextFormField(
              controller: confirmation,
              enabled: !busy,
              decoration: InputDecoration(
                labelText: 'Type ${widget.account['id']} to confirm',
              ),
              validator: (value) => value?.trim() == widget.account['id']
                  ? null
                  : 'Enter the exact account ID.',
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: reason,
              enabled: !busy,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Reason'),
              validator: requiredText,
            ),
            if (error != null) Text(error!),
            if (selected != null)
              FilledButton(
                onPressed: busy ? null : () => apply(selected!),
                child: Text('Assign ${accessLabels[selected]}'),
              ),
            if (widget.account['role'] != 'admin' && selected == null) ...[
              const SizedBox(height: 20),
              Text(
                'Account controls',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: adminDanger(context),
                ),
                onPressed: busy ? null : () => apply('suspend'),
                child: const Text('Suspend account'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: adminDanger(context),
                ),
                onPressed: busy ? null : () => apply('delete'),
                child: const Text('Delete account'),
              ),
            ],
            if (busy) const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }
}

class _SectionPreview extends StatelessWidget {
  const _SectionPreview(this.request);
  final Map request;
  @override
  Widget build(BuildContext context) {
    final section = request['section_number'].toString();
    final language = request['language'] as String;
    final act = request['act'] as String;
    final proposal = ApprovedProvision.fromDocument(
      request['document'],
      act: act,
      section: section,
      language: language,
    );
    return AdminScaffold(
      appBar: AppBar(title: const Text('Section preview')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${act.toUpperCase()} · Section $section · ${language.toUpperCase()}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: StatuteText(
                    title:
                        '$section. ${displaySectionHeading(proposal.heading)}.',
                    blocks: proposal.blocks,
                    text: '',
                    isDark: Theme.of(context).brightness == Brightness.dark,
                    isTelugu: language == 'te',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestedAt extends StatelessWidget {
  const _RequestedAt(this.timestamp);
  final String? timestamp;
  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(timestamp ?? '')?.toLocal();
    if (date == null) return const SizedBox.shrink();
    final locale = MaterialLocalizations.of(context);
    final time = locale.formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return Text(
      'Requested ${locale.formatShortDate(date)} · $time',
      style: Theme.of(context).textTheme.bodySmall,
    );
  }
}
