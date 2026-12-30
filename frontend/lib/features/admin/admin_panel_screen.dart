import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../account/providers/account_provider.dart';
import '../sections/services/approved_content.dart';
import 'admin_repository.dart';
import 'content_editor_screen.dart';

class AdminPanelScreen extends ConsumerStatefulWidget {
  const AdminPanelScreen({super.key});
  @override
  ConsumerState<AdminPanelScreen> createState() => _PanelState();
}

class _PanelState extends ConsumerState<AdminPanelScreen> {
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
    final request = ++generation;
    setState(() {
      loading = true;
      error = null;
      data = null;
    });
    try {
      final result = await ref
          .read(adminRepositoryProvider)
          .get('$page${page == 'stats' ? '' : '?offset=$offset'}');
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
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Administrator access required.')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(main ? 'Main Admin' : 'Content Admin'),
        actions: [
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
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              children: [
                for (final tab in [
                  'requests',
                  if (main) ...['stats', 'accounts'],
                ])
                  ChoiceChip(
                    label: Text(
                      tab == 'requests'
                          ? (main ? 'All requests' : 'My requests')
                          : tab == 'stats'
                          ? 'Statistics'
                          : 'Accounts',
                    ),
                    selected: page == tab,
                    onSelected: (_) {
                      setState(() {
                        page = tab;
                        offset = 0;
                      });
                      load();
                    },
                  ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Open a section and tap Edit to propose a change. Only approved edits reach readers.',
            ),
          ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(error!),
                          TextButton(
                            onPressed: load,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : page == 'stats'
                ? stats()
                : rows(),
          ),
          if (!loading && error == null && page != 'stats')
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

  Widget stats() => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      ListTile(
        title: const Text('Active sessions'),
        trailing: Text('${data['active_sessions']}'),
      ),
      for (final group in [
        ('accounts', 'Accounts'),
        ('active_accounts_by_role', 'Active accounts by role'),
        ('requests', 'Content requests'),
      ]) ...[
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: Text(group.$2, style: Theme.of(context).textTheme.titleLarge),
        ),
        for (final entry in (data[group.$1] as Map).entries)
          ListTile(
            title: Text('${entry.key}'),
            trailing: Text('${entry.value}'),
          ),
      ],
    ],
  );

  Widget rows() {
    final items = data as List;
    if (items.isEmpty) return const Center(child: Text('No records yet.'));
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) {
        final row = Map<String, dynamic>.from(items[i]);
        final account = page == 'accounts';
        return Card(
          child: ListTile(
            title: Text(
              account
                  ? '${row['display_name']} (${row['id']})'
                  : '${row['act'].toString().toUpperCase()} ${row['section_number']} / ${row['language']}',
            ),
            subtitle: Text(
              account
                  ? '${row['email']}\n${row['role']} / ${row['status']}'
                  : '${row['author_name']} (${row['author']})\n${row['status']} / ${row['reason']}',
            ),
            isThreeLine: true,
            trailing: const Icon(Icons.chevron_right),
            onTap:
                account &&
                    (row['role'] == 'admin' || row['status'] == 'deleted')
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
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Administrator access required.')),
      );
    }
    final before = row['before'] as Map;
    final after = row['document'] as Map;
    final oldBlocks = before['blocks'] as List;
    final newBlocks = after['blocks'] as List;
    final length = oldBlocks.length > newBlocks.length
        ? oldBlocks.length
        : newBlocks.length;
    return Scaffold(
      appBar: AppBar(title: Text('Request #${row['id']}')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('${row['author_name']} (${row['author']})'),
          Text(
            '${row['act'].toString().toUpperCase()} ${row['section_number']} / ${row['language']} / ${row['status']}',
          ),
          Text('Submitted: ${row['created_at']}'),
          const SizedBox(height: 16),
          Text('Reason: ${row['reason']}'),
          if (row['review_note'] != null)
            Text('Review note: ${row['review_note']}'),
          const SizedBox(height: 20),
          const Text(
            'Before and proposed changes',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          difference('Section heading', before['heading'], after['heading']),
          for (var i = 0; i < length; i++)
            difference(
              'Block ${i + 1}',
              i < oldBlocks.length ? oldBlocks[i] : null,
              i < newBlocks.length ? newBlocks[i] : null,
            ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (role == 'admin' && row['status'] == 'pending') ...[
            TextField(
              controller: note,
              enabled: !busy,
              maxLength: 2000,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Review note'),
            ),
            FilledButton(
              onPressed: busy ? null : () => decide('approve'),
              child: const Text('Approve and publish'),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => decide('reject'),
              child: const Text('Reject'),
            ),
            if (busy) const LinearProgressIndicator(),
          ],
        ],
      ),
    );
  }

  Widget difference(String label, dynamic before, dynamic after) {
    final changed = jsonEncode(before) != jsonEncode(after);
    String display(dynamic value) => value == null
        ? '(none)'
        : value is Map
        ? '${value['kind']} ${value['marker']}\n${value['text']}'
        : value.toString();
    return Card(
      color: changed ? Theme.of(context).colorScheme.secondaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$label / ${changed ? 'Changed' : 'Unchanged'}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (changed) ...[
              const Text('Before'),
              SelectableText(display(before)),
              const Divider(),
              const Text('Proposed'),
            ],
            SelectableText(display(after)),
          ],
        ),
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

  Future<void> apply(String action) async {
    if (!form.currentState!.validate()) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$action ${widget.account['id']}?'),
        content: Text(
          action == 'delete'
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
            child: Text(
              action == 'delete' ? 'Delete account' : 'Suspend account',
            ),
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
      await ref
          .read(adminRepositoryProvider)
          .post('accounts/${widget.account['id']}', {
            'action': action,
            'confirmation': confirmation.text.trim(),
            'reason': reason.text.trim(),
          });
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
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Main Admin access required.')),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Manage account')),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              '${widget.account['display_name']} / ${widget.account['email']}',
            ),
            const Text(
              'These actions require signing in within the last 5 minutes. If requested, return to Profile, sign out and sign in again.',
            ),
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
            TextFormField(
              controller: reason,
              enabled: !busy,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Reason'),
              validator: requiredText,
            ),
            if (error != null) Text(error!),
            FilledButton(
              onPressed: busy ? null : () => apply('suspend'),
              child: const Text('Suspend account'),
            ),
            OutlinedButton(
              onPressed: busy ? null : () => apply('delete'),
              child: const Text('Delete account'),
            ),
            if (busy) const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
