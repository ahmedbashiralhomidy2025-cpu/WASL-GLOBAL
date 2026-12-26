import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'backend_config.dart';

class ModerationAdminPage extends StatefulWidget {
  const ModerationAdminPage({super.key});
  @override
  State<ModerationAdminPage> createState() => _ModerationAdminPageState();
}

class _ModerationAdminPageState extends State<ModerationAdminPage> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _reports = [];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final role = waslSupabase.auth.currentUser?.appMetadata['role'];
    if (role != 'admin' && role != 'moderator') {
      if (mounted) setState(() { _loading = false; _error = 'Moderator access is not assigned to this account.'; });
      return;
    }
    setState(() { _loading = true; _error = null; });
    try {
      final response = await waslSupabase.functions.invoke('moderation-admin', body: {'action': 'list'});
      if (response.status != 200) throw Exception(response.data is Map ? response.data['error'] ?? 'Unable to load reports.' : 'Unable to load reports.');
      final rows = response.data is Map ? response.data['reports'] : null;
      if (!mounted) return;
      setState(() {
        _reports = rows is List ? rows.whereType<Map>().map((row) => Map<String, dynamic>.from(row)).toList() : <Map<String, dynamic>>[];
        _loading = false;
      });
    } catch (error) {
      if (mounted) setState(() { _loading = false; _error = error.toString(); });
    }
  }

  Future<void> _resolve(Map<String, dynamic> report, String status) async {
    final label = status == 'actioned' ? 'Disable the reported content and close this report?' : status == 'dismissed' ? 'Dismiss this report?' : 'Move this report into review?';
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Confirm moderation action'), content: Text(label),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirm'))],
    ));
    if (confirmed != true) return;
    try {
      final response = await waslSupabase.functions.invoke('moderation-admin', body: {
        'action': 'resolve', 'report_id': report['id'], 'status': status,
        'note': status == 'actioned' ? 'Reported content disabled by moderator.' : status == 'dismissed' ? 'Report reviewed and dismissed.' : 'Report assigned for review.',
      });
      if (response.status != 200) throw Exception(response.data is Map ? response.data['error'] ?? 'Moderation action failed.' : 'Moderation action failed.');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Moderation action saved.')));
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not apply action: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = waslSupabase.auth.currentUser?.appMetadata['role'];
    final allowed = role == 'admin' || role == 'moderator';
    return Scaffold(
      appBar: AppBar(title: const Text('WASL Moderation'), actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded))]),
      body: !allowed ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('This account is not assigned a moderator role.', textAlign: TextAlign.center)))
        : _loading ? const Center(child: CircularProgressIndicator())
        : _error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 12), FilledButton(onPressed: _load, child: const Text('Try again'))])))
        : _reports.isEmpty ? const Center(child: Text('No open reports.'))
        : RefreshIndicator(onRefresh: _load, child: ListView.separated(
            padding: const EdgeInsets.all(16), itemCount: _reports.length, separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final report = _reports[index];
              final created = DateTime.tryParse(report['created_at']?.toString() ?? '');
              final date = created == null ? '' : created.toLocal().toString().split('.').first;
              return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 8, runSpacing: 8, children: [Chip(label: Text((report['status'] ?? 'pending').toString())), Chip(label: Text((report['target_type'] ?? '').toString())), Chip(label: Text((report['reason'] ?? '').toString()))]),
                Text('Report ' + report['id'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                if (date.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(date, style: Theme.of(context).textTheme.bodySmall)),
                const SizedBox(height: 10),
                Text((report['details'] ?? '').toString().isEmpty ? 'No additional details supplied.' : report['details'].toString()),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton(onPressed: () => _resolve(report, 'reviewing'), child: const Text('Review')),
                  FilledButton(onPressed: () => _resolve(report, 'actioned'), child: const Text('Disable content')),
                  TextButton(onPressed: () => _resolve(report, 'dismissed'), child: const Text('Dismiss')),
                ]),
              ])));
            },
          )),
    );
  }
}