import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/errors.dart';
import '../core/tour.dart';
import '../ui/skeleton.dart';
import 'api.dart';
import 'build_screen.dart';
import 'flag_form.dart';
import 'history.dart';
import 'live_preview.dart';

/// One flag request's design: the live 2D picture on top (beside the form on a
/// wide screen), the settings under it, undo/redo in the bar. The draft is
/// kept on the device per request, so leaving and coming back loses nothing.
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.request});
  final Map<String, dynamic> request;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  FlagSchema? _schema;
  DesignHistory? _history;
  final _preview = LivePreview();
  Object? _loadError;

  String get _draftKey => 'draft.${widget.request['id']}';

  /// Needs CRM's `latestVersionId` in /fm/requests (asked for 16.12).
  String? get _versionId => widget.request['latestVersionId'] as String?;

  /// The CRM's last version in place of the draft: one undoable step.
  Future<void> _openVersion() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final v = await FlagApi.version(_versionId!);
      final h = _history!;
      h.replace({...h.value, for (final e in v.entries) if (h.value.containsKey(e.key)) e.key: e.value});
      messenger.showSnackBar(SnackBar(
        content: Text('נפתחה גרסה ${widget.request['latestVersion']} מה-CRM'),
        action: SnackBarAction(label: 'ביטול', onPressed: h.undo),
      ));
    } catch (e) {
      showError(messenger, e, 'פתיחת הגרסה נכשלה');
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final schema = await FlagApi.schema();
      final prefs = await SharedPreferences.getInstance();
      final start = {...schema.defaults};
      final draft = prefs.getString(_draftKey);
      // A draft on this device first; else the request's last version (from
      // the PC or the phone); else the defaults.
      final saved = draft != null
          ? jsonDecode(draft) as Map<String, dynamic>
          : _versionId == null
              ? const <String, dynamic>{}
              : await FlagApi.version(_versionId!);
      // Only fields this server still knows: a draft may predate an engine update.
      for (final e in saved.entries) {
        if (start.containsKey(e.key)) start[e.key] = e.value;
      }
      if (!mounted) return;
      final history = DesignHistory(start)
        ..addListener(() {
          prefs.setString(_draftKey, jsonEncode(_history!.value));
          _preview.update(_history!.value);
        });
      setState(() {
        _schema = schema;
        _history = history;
      });
      _preview.update(start);
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  @override
  void dispose() {
    _history?.dispose();
    _preview.dispose();
    super.dispose();
  }

  /// Ctrl+Z, Ctrl+Y and Ctrl+Shift+Z by the key's place, so they work with a
  /// Hebrew keyboard layout too. Inside a text box, its own undo goes first.
  KeyEventResult _keys(FocusNode _, KeyEvent e) {
    final h = _history;
    if (h == null || e is KeyUpEvent || !HardwareKeyboard.instance.isControlPressed) {
      return KeyEventResult.ignored;
    }
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (e.physicalKey == PhysicalKeyboardKey.keyZ) {
      shift ? h.redo() : h.undo();
      return KeyEventResult.handled;
    }
    if (e.physicalKey == PhysicalKeyboardKey.keyY) {
      h.redo();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final h = _history;
    return Focus(
      autofocus: true,
      onKeyEvent: _keys,
      child: Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${widget.request['title'] ?? 'דגל'}', overflow: TextOverflow.ellipsis),
            if ('${widget.request['customer'] ?? ''}'.isNotEmpty)
              Text('${widget.request['customer']}',
                  style: Theme.of(context).textTheme.bodySmall),
          ]),
          leading: const TourTarget('editor.back', child: BackButton()),
          actions: [
            // Always built (disabled while loading), so the tour finds them.
            TourTarget(
              'editor.undo',
              child: ListenableBuilder(
                listenable: h ?? _preview,
                builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'ביטול (Ctrl+Z)',
                    icon: const Icon(Icons.undo),
                    onPressed: h != null && h.canUndo ? h.undo : null,
                  ),
                  IconButton(
                    tooltip: 'חזרה (Ctrl+Y)',
                    icon: const Icon(Icons.redo),
                    onPressed: h != null && h.canRedo ? h.redo : null,
                  ),
                ]),
              ),
            ),
            if (_versionId != null && h != null)
              IconButton(
                tooltip: 'פתיחת גרסה ${widget.request['latestVersion']} מה-CRM',
                icon: const Icon(Icons.history),
                onPressed: _openVersion,
              ),
          ],
        ),
        body: TourTarget('editor.preview', child: _body()),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TourTarget(
              'editor.build',
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                icon: const Icon(Icons.view_in_ar),
                label: const Text('תלת מימד ושליחה'),
                onPressed: h == null
                    ? null
                    : () => Navigator.push(context, MaterialPageRoute<void>(
                        builder: (_) => BuildScreen(request: widget.request, options: h.value))),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(errorText(_loadError!, 'טעינת ההגדרות נכשלה'), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: const Text('לנסות שוב')),
          ]),
        ),
      );
    }
    final s = _schema, h = _history;
    if (s == null || h == null) return const SkeletonList();
    final form = FlagForm(sections: s.sections, history: h);
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth >= 900) {
        return Row(children: [
          Expanded(child: Padding(padding: const EdgeInsets.all(12), child: PreviewPanel(_preview))),
          SizedBox(width: 440, child: SingleChildScrollView(child: form)),
        ]);
      }
      return Column(children: [
        SizedBox(
          height: (box.maxHeight * 0.32).clamp(160, 320),
          child: Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 4), child: PreviewPanel(_preview)),
        ),
        Expanded(child: SingleChildScrollView(child: form)),
      ]);
    });
  }
}

/// The server's 2D picture, its width and the letter height it reached.
class PreviewPanel extends StatelessWidget {
  const PreviewPanel(this.preview, {super.key});
  final LivePreview preview;

  @override
  Widget build(BuildContext context) => Card(
          clipBehavior: Clip.antiAlias,
          child: ListenableBuilder(
            listenable: preview,
            builder: (context, _) {
              final p = preview.picture, err = preview.error;
              final muted = Theme.of(context).colorScheme.onSurfaceVariant;
              return Stack(children: [
                Positioned.fill(
                  child: p == null
                      ? Center(
                          child: err == null
                              ? const CircularProgressIndicator()
                              : const Icon(Icons.flag_outlined, size: 48))
                      : Padding(
                          padding: const EdgeInsets.all(8),
                          child: Image.memory(p.png, fit: BoxFit.contain, gaplessPlayback: true),
                        ),
                ),
                if (p != null)
                  PositionedDirectional(
                    start: 10,
                    bottom: 8,
                    child: Text(
                      'רוחב ${p.widthMm.toStringAsFixed(1)} מ״מ · אות ${p.fontMm.toStringAsFixed(1)} מ״מ',
                      style: TextStyle(color: muted, fontSize: 12),
                    ),
                  ),
                if (preview.loading)
                  const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2)),
                if (err != null)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Material(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(errorText(err), textAlign: TextAlign.center,
                            style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer)),
                      ),
                    ),
                  ),
              ]);
            },
          ),
        );
}
