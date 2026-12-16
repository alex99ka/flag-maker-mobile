import 'package:flutter/foundation.dart';

/// The design's settings with undo and redo. Quick changes to the same field
/// (dragging a slider, typing a name) merge into one step, so one undo takes
/// back the whole gesture rather than its last pixel.
class DesignHistory extends ChangeNotifier {
  DesignHistory(Map<String, dynamic> start, {this.mergeWindow = const Duration(seconds: 1)})
      : _value = Map.unmodifiable(start);

  static const limit = 1000;
  final Duration mergeWindow;

  Map<String, dynamic> _value;
  final _undo = <Map<String, dynamic>>[];
  final _redo = <Map<String, dynamic>>[];
  String? _lastKey;
  DateTime _lastAt = DateTime(0);

  Map<String, dynamic> get value => _value;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void set(String key, Object? v, {DateTime? now}) {
    if (_same(_value[key], v)) return;
    now ??= DateTime.now();
    final merge = key == _lastKey && now.difference(_lastAt) < mergeWindow && _undo.isNotEmpty;
    if (!merge) {
      _undo.add(_value);
      if (_undo.length > limit) _undo.removeAt(0);
    }
    _redo.clear();
    _lastKey = key;
    _lastAt = now;
    _value = Map.unmodifiable({..._value, key: v});
    notifyListeners();
  }

  /// A whole new design (a version opened from the CRM), undoable as one step.
  void replace(Map<String, dynamic> all) {
    _undo.add(_value);
    if (_undo.length > limit) _undo.removeAt(0);
    _redo.clear();
    _lastKey = null;
    _value = Map.unmodifiable(all);
    notifyListeners();
  }

  void undo() {
    if (!canUndo) return;
    _redo.add(_value);
    _value = _undo.removeLast();
    _lastKey = null;
    notifyListeners();
  }

  void redo() {
    if (!canRedo) return;
    _undo.add(_value);
    _value = _redo.removeLast();
    _lastKey = null;
    notifyListeners();
  }

  static bool _same(Object? a, Object? b) =>
      a is List && b is List ? listEquals(a, b) : a == b;
}
