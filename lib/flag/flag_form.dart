import 'package:flutter/material.dart';

import 'history.dart';

/// The settings, built from the server's schema: the server owns the fields,
/// labels and ranges, so the phone and the engine never disagree.
class FlagForm extends StatelessWidget {
  const FlagForm({super.key, required this.sections, required this.history});
  final List<Map<String, dynamic>> sections;
  final DesignHistory history;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: history,
        builder: (context, _) => Column(children: [
          for (final (i, s) in sections.indexed)
            Card(
              margin: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                key: PageStorageKey(s['id']),
                initiallyExpanded: i == 0,
                title: Text('${s['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                children: [
                  for (final f in (s['fields'] as List).cast<Map<String, dynamic>>())
                    FieldEditor(field: f, history: history),
                ],
              ),
            ),
        ]),
      );
}

class FieldEditor extends StatelessWidget {
  const FieldEditor({super.key, required this.field, required this.history});
  final Map<String, dynamic> field;
  final DesignHistory history;

  String get name => field['key'] as String;
  String get label => field['label'] as String;
  Object? get value => history.value[name];
  void set(Object? v) => history.set(name, v);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: switch (field['kind']) {
          'bool' => SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(label),
              value: value == true,
              onChanged: set,
            ),
          'choice' => _choice(context),
          'text' => _Text(label: label, value: '${value ?? ''}', onChanged: set,
              maxLength: field['max_length'] as int?),
          'names' => _names(),
          'number' => _Number(field: field, value: (value as num?)?.toDouble() ?? 0, onChanged: set),
          _ => const SizedBox.shrink(),
        },
      );

  Widget _choice(BuildContext context) {
    final byMode = field['choices_by_mode'] as Map?;
    final choices = ((byMode?[history.value['mode']] ?? field['choices']) as List)
        .cast<Map<String, dynamic>>();
    // Values may be numbers (font weight): compare as text, send the original.
    final current = choices.where((c) => '${c['value']}' == '$value').firstOrNull;
    return DropdownButtonFormField<String>(
      key: ValueKey('$name=$value'),
      initialValue: current == null ? null : '${current['value']}',
      isExpanded: true,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      items: [
        for (final c in choices)
          DropdownMenuItem(value: '${c['value']}', child: Text('${c['label']}')),
      ],
      onChanged: (v) => set(choices.firstWhere((c) => '${c['value']}' == v)['value']),
    );
  }

  Widget _names() {
    final names = [for (final n in (value as List?) ?? const []) '$n'];
    final max = field['max_items'] as int? ?? 4;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, n) in names.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Expanded(
              child: _Text(
                label: '$label ${i + 1}',
                value: n,
                maxLength: field['max_length'] as int?,
                onChanged: (v) => set([...names]..[i] = v),
              ),
            ),
            IconButton(
              tooltip: 'הסרה',
              icon: const Icon(Icons.close),
              onPressed: () => set([...names]..removeAt(i)),
            ),
          ]),
        ),
      if (names.length < max)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            icon: const Icon(Icons.add),
            label: Text('עוד שם (${names.length}/$max)'),
            onPressed: () => set([...names, '']),
          ),
        ),
    ]);
  }
}

/// A text box that follows the design when undo/redo changes it underneath.
class _Text extends StatefulWidget {
  const _Text({required this.label, required this.value, required this.onChanged, this.maxLength});
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final int? maxLength;

  @override
  State<_Text> createState() => _TextState();
}

class _TextState extends State<_Text> {
  late final _c = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(_Text old) {
    super.didUpdateWidget(old);
    if (_c.text != widget.value) _c.text = widget.value;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        maxLength: widget.maxLength,
        decoration: InputDecoration(
            labelText: widget.label, border: const OutlineInputBorder(), counterText: ''),
        onChanged: widget.onChanged,
      );
}

/// A number: a slider when the field has a range, − / + buttons always.
/// Percent fields are stored 0..1 and shown 0..100.
class _Number extends StatelessWidget {
  const _Number({required this.field, required this.value, required this.onChanged});
  final Map<String, dynamic> field;
  final double value;
  final ValueChanged<double> onChanged;

  double? _n(String k) => (field[k] as num?)?.toDouble();

  @override
  Widget build(BuildContext context) {
    final lo = _n('min'), hi = _n('max'), step = _n('step') ?? 1;
    final percent = field['percent'] == true;
    final unit = '${field['unit'] ?? ''}';
    double fix(double v) {
      v = (v / step).round() * step;
      if (lo != null && v < lo) v = lo;
      if (hi != null && v > hi) v = hi;
      return double.parse(v.toStringAsFixed(4));
    }

    final shown = percent ? value * 100 : value;
    final text = '${shown.toStringAsFixed(shown == shown.roundToDouble() ? 0 : (step * (percent ? 100 : 1) < 0.1 ? 2 : 1))} $unit';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text('${field['label']}')),
        IconButton(
          tooltip: 'פחות',
          icon: const Icon(Icons.remove),
          onPressed: lo != null && value <= lo ? null : () => onChanged(fix(value - step)),
        ),
        // Numbers and units read left to right inside the RTL row.
        SizedBox(
          width: 72,
          child: Text(text, textDirection: TextDirection.ltr, textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        ),
        IconButton(
          tooltip: 'יותר',
          icon: const Icon(Icons.add),
          onPressed: hi != null && value >= hi ? null : () => onChanged(fix(value + step)),
        ),
      ]),
      if (lo != null && hi != null && hi > lo)
        Slider(
          value: value.clamp(lo, hi),
          min: lo,
          max: hi,
          divisions: ((hi - lo) / step).round().clamp(1, 1000),
          semanticFormatterCallback: (_) => text,
          onChanged: (v) => onChanged(fix(v)),
        ),
    ]);
  }
}
