import 'dart:async';
import 'dart:developer';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'dio_interceptor.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  List<OfflineRequest> inMemoryQueue = [];

  final dio = Dio();
  final interceptor = OfflineQueueInterceptor(
    dio: dio,
    saveRequest: (req) async {
      inMemoryQueue.add(req);
    },
    loadRequests: () async => List.from(inMemoryQueue),
    deleteRequest: (req) async => inMemoryQueue.remove(req),
  );

  dio.interceptors.add(interceptor);

  Connectivity().onConnectivityChanged.listen((status) {
    if (status.contains(ConnectivityResult.wifi) ||
        status.contains(ConnectivityResult.mobile)) {
      interceptor.replayQueuedRequests();
    }
  });

  runApp(const MaterialApp(home: VideoTrackingPage()));
}

class VideoTrackingPage extends StatefulWidget {
  const VideoTrackingPage({super.key});

  @override
  State<VideoTrackingPage> createState() => _VideoTrackingPageState();
}

class _VideoTrackingPageState extends State<VideoTrackingPage> {
  late VideoPlayerController _controller;
  final List<int> _positions = [];
  Timer? _timer;
  bool _completedPrinted = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    _controller = VideoPlayerController.networkUrl(
      Uri.parse(
        'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
      ),
    );

    await _controller.initialize();
    _controller.play();

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!_controller.value.isInitialized) return;

      final position = _controller.value.position;
      final duration = _controller.value.duration;

      if (duration.inSeconds == 0) return;

      final progress = position.inSeconds / duration.inSeconds;

      if (position.inSeconds > 0 &&
          position.inSeconds % 10 == 0 &&
          !_positions.contains(position.inSeconds)) {
        _positions.add(position.inSeconds);
      }

      if (!_completedPrinted && progress >= 0.8) {
        log('get here');
        if (_isPositionsListValid(_positions)) {
          _completedPrinted = true;
          log('call request');
        } else {
          log('positions not valid');
        }
      }
    });

    setState(() {});
  }

  bool _isPositionsListValid(List<int> list) {
    if (list.length < 2) return false;

    for (int i = 1; i < list.length; i++) {
      final diff = list[i] - list[i - 1];
      if (diff > 12) {
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Video Tracker')),
      body: Center(
        child:
            _controller.value.isInitialized
                ? AspectRatio(
                  aspectRatio: _controller.value.aspectRatio,
                  child: VideoPlayer(_controller),
                )
                : const CircularProgressIndicator(),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          setState(() {
            _controller.value.isPlaying
                ? _controller.pause()
                : _controller.play();
          });
        },
        child: Icon(
          _controller.value.isPlaying ? Icons.pause : Icons.play_arrow,
        ),
      ),
    );
  }
}
