import 'package:flutter/material.dart';
import '../services/music_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final music = MusicService();
  late final TextEditingController _urlController;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: music.backendBaseUrl);
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _saveUrl() {
    music.setBackendUrl(_urlController.text);
    FocusScope.of(context).unfocus();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Backend URL saved')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Playback',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.blur_on),
            title: Text('Crossfade: ${music.crossfadeSeconds}s'),
            subtitle: const Text('Fade between tracks (0 = off)'),
          ),
          Slider(
            value: music.crossfadeSeconds.toDouble(),
            max: 12,
            divisions: 12,
            label: '${music.crossfadeSeconds}s',
            onChanged: (v) => music.setCrossfadeSeconds(v.round()),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.lyrics_outlined),
            title: const Text('Show lyrics when playing'),
            subtitle: const Text('Opens lyrics on the Now Playing screen'),
            value: music.showLyrics,
            onChanged: music.setShowLyrics,
          ),
          const Divider(height: 32),
          const Text(
            'Downloads',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _urlController,
            decoration: const InputDecoration(
              labelText: 'Backend server URL',
              helperText: 'Used for YouTube search and downloads',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _saveUrl(),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton(
              onPressed: _saveUrl,
              child: const Text('Save'),
            ),
          ),
          const Divider(height: 32),
          const Text(
            'About',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.info_outline),
            title: Text('Spotify Music App'),
            subtitle: Text('Local music player with YouTube downloads'),
          ),
        ],
      ),
    );
  }
}
