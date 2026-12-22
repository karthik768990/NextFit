import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'ports.dart';

/// Talks to the NextFit server over Tailscale HTTPS. Every request carries the token.
class HttpServerApi implements Server {
  HttpServerApi(String address, this.token, {http.Client? client}) : base = clean(address), _client = client ?? http.Client();
  final Uri base;
  final String token;
  final http.Client _client;

  /// Accepts "server.tail1234.ts.net" as well as a full address. The token is never sent unencrypted.
  static Uri clean(String s) {
    var t = s.trim();
    if (!t.contains('://')) t = 'https://$t';
    final u = Uri.parse(t);
    if (u.host.isEmpty) throw const FormatException('This is not a server address.');
    if (u.scheme != 'https' && u.host != '127.0.0.1') throw const FormatException('The address must start with https://');
    return Uri(scheme: u.scheme, host: u.host, port: u.hasPort ? u.port : null);
  }

  Map<String, String> get _auth => {'Authorization': 'Bearer $token'};
  Uri _u(String path, [Map<String, String>? q]) => base.replace(path: path, queryParameters: q);

  Future<http.Response> _go(Future<http.Response> Function() call, {int seconds = 30}) async {
    final http.Response r;
    try {
      r = await call().timeout(Duration(seconds: seconds));
    } on SocketException {
      throw Offline();
    } on TimeoutException {
      throw Offline();
    } on HandshakeException {
      throw Offline();
    } on http.ClientException {
      throw Offline();
    }
    if (r.statusCode < 300) return r;
    if (r.statusCode == 502 || r.statusCode == 504) throw Offline(); // Tailscale answers, NextFit does not
    var message = 'The server answered with error ${r.statusCode}.', missing = <String>[];
    try {
      final d = jsonDecode(utf8.decode(r.bodyBytes))['detail'];
      if (d is String) message = d;
      if (d is Map) {
        message = d['message'];
        missing = [for (final x in d['missing']) x as String];
      }
    } catch (_) {}
    throw ServerError(r.statusCode, r.statusCode == 401 ? 'The token is wrong.' : message, missing: missing);
  }

  dynamic _json(http.Response r) => jsonDecode(utf8.decode(r.bodyBytes));
  Future<http.Response> _get(String path, {Map<String, String>? q, int seconds = 30}) => _go(() => _client.get(_u(path, q), headers: _auth), seconds: seconds);
  Future<http.Response> _send(String method, String path, Object body, {int seconds = 60}) => _go(() async {
        final r = http.Request(method, _u(path))..headers.addAll({..._auth, 'Content-Type': 'application/json'})..body = jsonEncode(body);
        return http.Response.fromStream(await _client.send(r));
      }, seconds: seconds);
  Future<http.Response> _upload(String path, Uint8List photo, String name, Map<String, String> fields) => _go(() async {
        final r = http.MultipartRequest('POST', _u(path))
          ..headers.addAll(_auth)..fields.addAll(fields)..files.add(http.MultipartFile.fromBytes('photo', photo, filename: name));
        return http.Response.fromStream(await _client.send(r));
      }, seconds: 300);

  @override
  Future<AppRelease?> latestApp() async {
    try {
      return AppRelease.fromJson(_json(await _get('/app/latest', seconds: 20)));
    } on ServerError catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  @override
  Future<void> downloadApp(File to, void Function(int received) progress) async {
    final http.StreamedResponse r;
    try {
      r = await _client.send(http.Request('GET', _u('/app/apk'))..headers.addAll(_auth)).timeout(const Duration(seconds: 30));
    } on SocketException {
      throw Offline();
    } on TimeoutException {
      throw Offline();
    } on HandshakeException {
      throw Offline();
    } on http.ClientException {
      throw Offline();
    }
    if (r.statusCode >= 300) throw ServerError(r.statusCode, r.statusCode == 401 ? 'The token is wrong.' : 'The update could not be downloaded (${r.statusCode}).');
    final out = to.openWrite();
    var got = 0;
    try {
      // A stalled connection ends the download instead of hanging for ever.
      await for (final chunk in r.stream.timeout(const Duration(seconds: 60))) {
        out.add(chunk);
        progress(got += chunk.length);
      }
    } on TimeoutException {
      throw Offline();
    } on http.ClientException {
      throw Offline();
    } finally {
      await out.close();
    }
  }

  @override
  Future<Map<String, dynamic>> health() async => _json(await _get('/health', seconds: 15));
  @override
  Future<Map<String, dynamic>> ingest(String id, Uint8List photo, String fileName, String? slot) async => _json(await _upload('/items/ingest', photo, fileName, {'id': id, 'slot': ?slot}));
  @override
  Future<void> saveItem(String id, Map<String, dynamic> body) => _send('PUT', '/items/$id', body);
  @override
  Future<void> deleteItem(String id) => _go(() => _client.delete(_u('/items/$id'), headers: _auth));
  @override
  Future<List<Map<String, dynamic>>> items() async => (_json(await _get('/items')) as List).cast();
  @override
  Future<Uint8List> itemImage(String id, String which) async => (await _get('/items/$id/$which', seconds: 120)).bodyBytes;
  @override
  Future<void> uploadBody(Uint8List photo, String fileName) => _upload('/mannequin', photo, fileName, const {});
  @override
  Future<List<JobInfo>> render(List<RenderRequest> outfits) async =>
      [for (final j in _json(await _send('POST', '/render', {'outfits': [for (final o in outfits) o.toJson()]}))['jobs'] as List) JobInfo.fromJson(j)];
  @override
  Future<JobInfo> job(String id) async => JobInfo.fromJson(_json(await _get('/render/status/$id')));
  @override
  Future<Uint8List> picture(String jobId, String size) async => (await _get('/render/$jobId/image', q: {'size': size}, seconds: 180)).bodyBytes;
  @override
  Future<void> putBackup(Map<String, dynamic> body) => _send('PUT', '/backup', body, seconds: 120);
  @override
  Future<Map<String, dynamic>?> getBackup() async {
    try {
      return _json(await _get('/backup', seconds: 120));
    } on ServerError catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }
}
