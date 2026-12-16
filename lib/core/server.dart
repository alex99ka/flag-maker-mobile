import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import 'errors.dart';

bool get hasServer => AppConfig.serverUrl.isNotEmpty;

/// Calls the home server with the signed-in user's Firebase ID token (a JWT),
/// which the server checks on every route. Every call has a timeout. Returns
/// the decoded JSON: a map, or a list for list routes.
/// Bytes (a picture) from the server, with the same token and timeout.
Future<Uint8List> serverBytes(String path,
    {Duration timeout = const Duration(seconds: 30)}) async {
  if (!hasServer) throw Errors.serverDown;
  final token = await FirebaseAuth.instance.currentUser?.getIdToken();
  final res = await http.get(Uri.parse('${AppConfig.serverUrl}$path'),
      headers: {if (token != null) 'Authorization': 'Bearer $token'}).timeout(timeout);
  if (res.statusCode >= 400) {
    throw ServerException(res.statusCode, utf8.decode(res.bodyBytes));
  }
  return res.bodyBytes;
}

Future<dynamic> server(
  String method,
  String path, [
  Map<String, dynamic>? body,
  Duration timeout = const Duration(seconds: 30),
]) async {
  if (!hasServer) throw Errors.serverDown;
  final token = await FirebaseAuth.instance.currentUser?.getIdToken();
  final req = http.Request(method, Uri.parse('${AppConfig.serverUrl}$path'))
    ..headers['Content-Type'] = 'application/json';
  if (token != null) req.headers['Authorization'] = 'Bearer $token';
  if (body != null) req.body = jsonEncode(body);
  final res = await http.Response.fromStream(await req.send().timeout(timeout))
      .timeout(timeout);
  if (res.statusCode >= 400) {
    throw ServerException(res.statusCode, utf8.decode(res.bodyBytes));
  }
  return res.bodyBytes.isEmpty ? <String, dynamic>{} : jsonDecode(utf8.decode(res.bodyBytes));
}
