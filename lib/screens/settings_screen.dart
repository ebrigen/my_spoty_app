import 'package:http/http.dart' as http;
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

  bool _testing = false;

  /// Calls the server's /status endpoint (cheap, no side effects) with the
  /// address currently typed, saved or not.
  Future<void> _testConnection() async {
    final typed = _urlController.text.trim();
    final base = typed.isEmpty ? kDefaultBackendBaseUrl : typed;
    setState(() => _testing = true);
    String message;
    final started = DateTime.now();
    try {
      final res = await http
          .get(Uri.parse('$base/status/AAAAAAAAAAA'))
          .timeout(const Duration(seconds: 6));
      final ms = DateTime.now().difference(started).inMilliseconds;
      message = res.statusCode == 200
          ? 'Connected to the server ($ms ms)'
          : 'Server answered with status ${res.statusCode} - is this the right address?';
    } catch (e) {
      message = 'Cannot reach $base. Check the address, that the server is '
          'running and, away from home, that Tailscale is on.';
    }
    if (!mounted) return;
    setState(() => _testing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 5)),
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
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.graphic_eq),
            title: const Text('Sync lyrics from the audio'),
            subtitle: const Text(
                'The server listens to the song to time each line (slower the first time)'),
            value: music.syncLyricsFromServer,
            onChanged: music.setSyncLyricsFromServer,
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
              hintText: kTailscaleUrlHint,
              helperText: 'Used for YouTube search and downloads. A Tailscale '
                  'address (100.x.x.x) works from anywhere.',
              helperMaxLines: 3,
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _saveUrl(),
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                onPressed: _testing ? null : _testConnection,
                icon: _testing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.wifi_tethering),
                label: const Text('Test connection'),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _saveUrl,
                child: const Text('Save'),
              ),
            ],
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
