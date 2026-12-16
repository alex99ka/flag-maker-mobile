import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors.dart';
import 'api.dart';

/// Asks the server for a new 2D picture shortly after the settings stop
/// changing. Only the newest answer is shown; an older one arriving late is
/// dropped. The last good picture stays up while a new one is on its way.
class LivePreview extends ChangeNotifier {
  LivePreview({this.fetch = FlagApi.preview, this.delay = const Duration(milliseconds: 150)});

  final Future<Preview> Function(Map<String, dynamic>) fetch;
  final Duration delay;

  Preview? picture;
  AppError? error;
  bool loading = false;
  Timer? _timer;
  int _asked = 0;

  void update(Map<String, dynamic> options) {
    _timer?.cancel();
    _timer = Timer(delay, () => _ask(options));
  }

  Future<void> _ask(Map<String, dynamic> options) async {
    final n = ++_asked;
    loading = true;
    notifyListeners();
    try {
      final p = await fetch(options);
      if (n != _asked) return;
      picture = p;
      error = null;
    } catch (e) {
      if (n != _asked) return;
      error = classify(e);
    }
    loading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
