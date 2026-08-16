import 'package:flutter/material.dart';

import '../database/app_database.dart';
import 'import_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<Map<String, Object?>>> _listsFuture;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    _listsFuture = AppDatabase.instance.getOutreachLists();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Outreach Lists')),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _listsFuture,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final lists = snapshot.data!;
          if (lists.isEmpty) {
            return const Center(
              child: Text('No lists yet. Import a file to get started.'),
            );
          }
          return ListView.builder(
            itemCount: lists.length,
            itemBuilder: (context, i) {
              final l = lists[i];
              final total = l['total_count'] as int;
              final valid = l['valid_count'] as int;
              final invalid = l['invalid_count'] as int;
              final dup = l['duplicate_count'] as int;
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: ListTile(
                  title: Text(l['name'] as String),
                  subtitle: Text(
                      '$total contacts · $valid valid · $invalid invalid · $dup duplicates'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    // Calling-session screen is next engineering task —
                    // not wired yet, so this list is display-only for now.
                  },
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.upload_file),
        label: const Text('Import Contacts'),
        onPressed: () async {
          final imported = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => const ImportScreen()),
          );
          if (imported == true) {
            setState(_refresh);
          }
        },
      ),
    );
  }
}
