import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/errors.dart';
import '../core/tour.dart';
import '../ui/theme.dart';
import 'api.dart';

/// The server's 3D: 36 turns to drag through with a finger, the flag alone or
/// on the handle, then "send to the CRM" (Bambu makes the 3MF on the server;
/// the phone never gets the file). Leaving mid-send is fine: a push says when
/// the version is up.
class BuildScreen extends StatefulWidget {
  const BuildScreen({super.key, required this.request, required this.options});
  final Map<String, dynamic> request;
  final Map<String, dynamic> options;

  @override
  State<BuildScreen> createState() => _BuildScreenState();
}

class _BuildScreenState extends State<BuildScreen> {
  String? _id;
  Map<String, dynamic> _state = const {'state': 'starting'};
  Object? _error; // the server could not be asked at all
  Timer? _poll;
  final _sheets = <bool, Uint8List>{};
  bool _assembled = false;
  final _note = TextEditingController();

  String get _s => '${_state['state']}';
  String get _title => '${widget.request['title'] ?? ''}';

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _note.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _state = const {'state': 'starting'};
      _sheets.clear();
    });
    try {
      _id = await FlagApi.startBuild(widget.options);
      _watch();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _watch() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => _check());
  }

  Future<void> _check() async {
    try {
      final st = await FlagApi.build(_id!);
      if (!mounted) return;
      if (!{'building', 'sending'}.contains(st['state'])) _poll?.cancel();
      if (st['state'] == 'built' && _sheets.isEmpty) await _load(false);
      if (mounted) setState(() => _state = st);
    } catch (e) {
      _poll?.cancel();
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _load(bool assembled) async {
    if (_sheets.containsKey(assembled)) return;
    _sheets[assembled] = await FlagApi.spin(_id!, assembled: assembled);
  }

  Future<void> _show(bool assembled) async {
    try {
      await _load(assembled);
      if (mounted) setState(() => _assembled = assembled);
    } catch (e) {
      if (mounted) showError(ScaffoldMessenger.of(context), e, 'התמונות לא נטענו');
    }
  }

  Future<void> _send() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('לשלוח ל-CRM?'),
        content: Text('גרסה חדשה תעלה לבקשה "$_title" ותופיע ללקוח. Bambu בשרת מכין את הקובץ.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ביטול')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('שליחה')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await FlagApi.send(_id!, requestId: '${widget.request['id']}', note: _note.text.trim(), title: _title);
      setState(() => _state = {..._state, 'state': 'sending', 'step': 'bambu'});
      _watch();
    } catch (e) {
      showError(messenger, e, 'השליחה לא התחילה');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('תלת מימד · $_title', overflow: TextOverflow.ellipsis)),
        body: SafeArea(child: _body()),
      );

  Widget _body() {
    if (_error != null) {
      return _Message(errorText(_error!, 'השרת לא ענה'),
          action: FilledButton(onPressed: _start, child: const Text('לנסות שוב')));
    }
    if (_s == 'starting' || _s == 'building') {
      return const _Message('השרת מצייר את הדגל מ-36 כיוונים…\nבדרך כלל כ-15 שניות.', busy: true);
    }
    if (_s == 'failed') {
      final e = fromServer('${_state['code'] ?? 'M2'}', '${_state['error'] ?? ''}');
      return _Message(errorText(e, 'בניית התלת מימד נכשלה'),
          action: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('חזרה לעריכה')));
    }
    final sheet = _sheets[_assembled] ?? _sheets[false];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_state['assembled'] == true)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('הדגל'), icon: Icon(Icons.flag_outlined)),
              ButtonSegment(value: true, label: Text('על הידית'), icon: Icon(Icons.mic_none)),
            ],
            selected: {_assembled},
            onSelectionChanged: (v) => _show(v.first),
          ),
        ),
      Expanded(
        child: TourTarget(
          'build.spin',
          child: sheet == null ? const Center(child: CircularProgressIndicator()) : SpinViewer(sheet),
        ),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: _sendArea()),
    ]);
  }

  Widget _sendArea() {
    switch (_s) {
      case 'sending':
        final upload = _state['step'] == 'upload';
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(upload ? '2/2 מעלה ל-CRM…' : '1/2 Bambu מכין את הפרויקט ובודק אותו…', textAlign: TextAlign.center),
          const SizedBox(height: 8),
          const LinearProgressIndicator(),
          const SizedBox(height: 4),
          Text('אפשר לצאת מהמסך: תגיע התראה כשהגרסה עלתה.',
              textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]);
      case 'sent':
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('גרסה ${_state['version']} עלתה ל-CRM ✓',
              textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('חזרה לעריכה')),
        ]);
      default: // built, send_failed
        final failed = _s == 'send_failed';
        final quote = estimateText(_state['estimate']);
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (quote != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(quote, textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
          if (failed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                errorText(fromServer('${_state['code'] ?? 'B1'}', '${_state['error'] ?? ''}'), 'השליחה נכשלה'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          TextField(
            controller: _note,
            maxLength: 1000,
            decoration: const InputDecoration(
                labelText: 'הערה לגרסה (לא חובה)', border: OutlineInputBorder(), counterText: ''),
          ),
          const SizedBox(height: 8),
          TourTarget(
            'build.send',
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                  backgroundColor: AppTokens.bambu, minimumSize: const Size.fromHeight(48)),
              icon: const Icon(Icons.cloud_upload_outlined),
              label: Text(failed ? 'לנסות לשלוח שוב' : 'שליחה ל-CRM'),
              onPressed: _send,
            ),
          ),
        ]);
    }
  }
}

/// The server's quote (Gift Factory's rates; a volume estimate, not sliced):
/// "≈ 52 גרם · 1:20 שעות · מחיר מוצע ₪45 (עלות ₪30)". Null without one.
String? estimateText(Object? e) {
  if (e is! Map) return null;
  final minutes = (e['printMinutes'] as num?)?.round() ?? 0;
  final grams = (e['grams'] as num?) ?? 0;
  String ils(Object? agorot) => '₪${(((agorot as num?) ?? 0) / 100).ceil()}';
  final unpriced = [for (final c in (e['unpriced'] as List?) ?? const []) '$c'];
  return [
    '≈ ${grams.round()} גרם',
    '${minutes ~/ 60}:${(minutes % 60).toString().padLeft(2, '0')} שעות הדפסה',
    'מחיר מוצע ${ils(e['suggestedAgorot'])} (עלות ${ils(e['costAgorot'])})',
    if (unpriced.isNotEmpty) 'בלי מחיר ל: ${unpriced.join(', ')}',
  ].join(' · ');
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action, this.busy = false});
  final String text;
  final Widget? action;
  final bool busy;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (busy) const Padding(padding: EdgeInsets.only(bottom: 16), child: CircularProgressIndicator()),
            Text(text, textAlign: TextAlign.center),
            if (action != null) Padding(padding: const EdgeInsets.only(top: 12), child: action),
          ]),
        ),
      );
}

/// The 6 × 6 sheet of turns (10° apart). Dragging sideways turns the model;
/// the arrows step one turn, for a mouse or a screen reader.
class SpinViewer extends StatefulWidget {
  const SpinViewer(this.sheet, {super.key});
  final Uint8List sheet;

  static const frames = 36, grid = 6, pixelsPerTurn = 8.0;

  @override
  State<SpinViewer> createState() => _SpinViewerState();
}

class _SpinViewerState extends State<SpinViewer> {
  ui.Image? _image;
  int _frame = 0;
  double _drag = 0;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(SpinViewer old) {
    super.didUpdateWidget(old);
    if (!identical(old.sheet, widget.sheet)) _decode();
  }

  Future<void> _decode() async {
    final image = await decodeImageFromList(widget.sheet);
    if (mounted) setState(() => _image = image);
  }

  void _turn(int by) => setState(() => _frame = (_frame + by) % SpinViewer.frames);

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const Center(child: CircularProgressIndicator());
    return Semantics(
      label: 'הדגל בתלת מימד, סיבוב ${_frame * 10} מעלות',
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (d) {
              _drag += d.delta.dx;
              final steps = (_drag / SpinViewer.pixelsPerTurn).truncate();
              if (steps != 0) {
                _drag -= steps * SpinViewer.pixelsPerTurn;
                _turn(steps);
              }
            },
            child: CustomPaint(painter: _Frame(image, _frame)),
          ),
        ),
        PositionedDirectional(
          start: 4,
          top: 0,
          bottom: 0,
          child: Center(
              child: IconButton(tooltip: 'סיבוב', icon: const Icon(Icons.chevron_left), onPressed: () => _turn(1))),
        ),
        PositionedDirectional(
          end: 4,
          top: 0,
          bottom: 0,
          child: Center(
              child: IconButton(tooltip: 'סיבוב לצד השני', icon: const Icon(Icons.chevron_right), onPressed: () => _turn(-1))),
        ),
      ]),
    );
  }
}

class _Frame extends CustomPainter {
  _Frame(this.image, this.frame);
  final ui.Image image;
  final int frame;

  @override
  void paint(Canvas canvas, Size size) {
    final tile = image.width / SpinViewer.grid;
    final src = Rect.fromLTWH((frame % SpinViewer.grid) * tile, (frame ~/ SpinViewer.grid) * tile, tile, tile);
    final side = size.shortestSide;
    final dst = Rect.fromCenter(center: size.center(Offset.zero), width: side, height: side);
    canvas.drawImageRect(image, src, dst, Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_Frame old) => old.frame != frame || old.image != image;
}
