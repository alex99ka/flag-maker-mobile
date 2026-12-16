import 'dart:convert';
import 'dart:typed_data';

import '../core/server.dart';

/// The flag routes on the home server. The phone only edits settings; every
/// picture, model and file is made there.
abstract final class FlagApi {
  /// The settings form (sections of fields) and its defaults.
  static Future<FlagSchema> schema() async =>
      FlagSchema.fromJson(await server('GET', '/api/schema') as Map<String, dynamic>);

  /// A 2D picture of the flag for these settings, as PNG bytes.
  static Future<Preview> preview(Map<String, dynamic> options) async {
    final r = await server('POST', '/api/preview', {'options': options},
        const Duration(seconds: 15)) as Map<String, dynamic>;
    return Preview(base64.decode(r['png'] as String),
        (r['width_mm'] as num).toDouble(), (r['effective_font_mm'] as num).toDouble());
  }

  /// The CRM's open flag requests: {id, title, customer, qty, latestVersion, updated}.
  static Future<List<Map<String, dynamic>>> requests() async =>
      [for (final r in await server('GET', '/api/requests') as List) r as Map<String, dynamic>];

  /// A saved CRM version (from the PC or the phone) as settings.
  static Future<Map<String, dynamic>> version(String id) async =>
      ((await server('GET', '/api/versions/${Uri.encodeComponent(id)}')
          as Map<String, dynamic>)['options'] as Map).cast<String, dynamic>();
}

class Preview {
  const Preview(this.png, this.widthMm, this.fontMm);
  final Uint8List png;
  final double widthMm;
  final double fontMm;
}

class FlagSchema {
  const FlagSchema(this.engine, this.sections, this.defaults);
  final String engine;
  final List<Map<String, dynamic>> sections;
  final Map<String, dynamic> defaults;

  factory FlagSchema.fromJson(Map<String, dynamic> j) => FlagSchema(
        '${j['engine']}',
        [for (final s in j['sections'] as List) s as Map<String, dynamic>],
        (j['defaults'] as Map).cast<String, dynamic>(),
      );
}
