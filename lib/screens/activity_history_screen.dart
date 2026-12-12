import 'package:flutter/material.dart';
import '../models/activity_entry.dart';
import '../services/music_service.dart';

class ActivityHistoryScreen extends StatefulWidget {
  const ActivityHistoryScreen({super.key});

  @override
  State<ActivityHistoryScreen> createState() => _ActivityHistoryScreenState();
}

class _ActivityHistoryScreenState extends State<ActivityHistoryScreen> {
  final music = MusicService();

  @override
  void initState() {
    super.initState();
    music.addListener(_onChange);
  }

  @override
  void dispose() {
    music.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() => setState(() {});

  String _fmt(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final entries = music.activityLog.reversed.toList(); // newest first
    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity history'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: 'Clear history',
            onPressed: entries.isEmpty ? null : music.clearActivityLog,
          ),
        ],
      ),
      body: entries.isEmpty
          ? const Center(child: Text('No operations yet'))
          : ListView.separated(
              itemCount: entries.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final e = entries[i];
                final (icon, color) = switch (e.status) {
                  ActivityStatus.started => (Icons.sync, Colors.blueGrey),
                  ActivityStatus.success => (Icons.check_circle, Colors.green),
                  ActivityStatus.error => (Icons.error, Colors.red),
                };
                return ListTile(
                  leading: Icon(icon, color: color),
                  title: Text('${e.operation}: ${e.subject}'),
                  subtitle: Text(
                    [
                      _fmt(e.time),
                      if (e.message != null) e.message!,
                    ].join('\n'),
                  ),
                  isThreeLine: e.message != null,
                );
              },
            ),
    );
  }
}
