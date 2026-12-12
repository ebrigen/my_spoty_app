import 'package:flutter/material.dart';
import 'spotify_music_app.dart';
import 'package:provider/provider.dart';
import 'services/music_service.dart';
import 'services/notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final musicService = MusicService();
  await musicService.loadState();
  musicService.attachAudioListeners();
  await NotificationService.instance.init();

  runApp(
    ChangeNotifierProvider.value(
      value: musicService,
      child: MusicApp(),
    ),
  );

  // continue downloads that were still pending when the app was last closed
  musicService.resumePendingDownloads();
}
