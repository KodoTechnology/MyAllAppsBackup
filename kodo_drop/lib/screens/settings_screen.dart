import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _openReleases(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final opened = await launchUrl(
        Uri.parse(
          'https://github.com/KodoTechnology/KodoDrop/releases/tag/Release',
        ),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not open the releases page.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Could not open the releases page: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('Kodo Drop'),
          subtitle: Text('Cross-platform local file sharing'),
        ),
        const Divider(),
        const ListTile(
          leading: Icon(Icons.wifi),
          title: Text('Network'),
          subtitle: Text('Local network transfer • TCP port 4040'),
        ),
        const ListTile(
          leading: Icon(Icons.lock_outline),
          title: Text('Security'),
          subtitle: Text('Local TCP transfer with SHA-256 file verification'),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.download_outlined),
          title: const Text(
            'Kodo Drop for Android, iOS/iPadOS, macOS, Windows, and Linux',
          ),
          subtitle: const Text('Open the latest release in your browser'),
          onTap: () => _openReleases(context),
        ),
      ],
    );
  }
}
