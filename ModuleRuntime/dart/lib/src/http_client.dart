// The `Client` Mangayomi's Dart sources use, as a package:http client whose requests the app
// sends (through the module runtime's httpRequest: the app's cookies, its user agent, and its
// browser checks).
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'host.dart';

class NobuClient extends http.BaseClient {
  NobuClient({Map<String, dynamic>? options}) : options = options ?? const {};

  /// What a source passed as `reqcopyWith`: `followRedirects`, `noFollowRedirects`, ...
  final Map<String, dynamic> options;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bytes = await request.finalize().toBytes();
    final follow = options['followRedirects'] != false &&
        options['noFollowRedirects'] != true &&
        request.followRedirects;
    final answer = (await hostAsync('request', [
      {
        'url': request.url.toString(),
        'method': request.method,
        'headers': request.headers,
        if (bytes.isNotEmpty) 'bodyBase64': base64Encode(bytes),
        'followRedirects': follow,
      },
    ]))! as Map;
    final headers = <String, String>{};
    (answer['headers'] as Map? ?? {}).forEach((name, value) {
      headers[name.toString().toLowerCase()] = value.toString();
    });
    // package:http reads a body with no charset as Latin-1; pages without one are nearly all UTF-8.
    final type = headers['content-type'];
    if (type != null && !type.toLowerCase().contains('charset') && _textual(type)) {
      headers['content-type'] = '$type; charset=${answer['charset'] ?? 'utf-8'}';
    }
    final body = base64Decode(answer['bodyBase64'] as String? ?? '');
    return http.StreamedResponse(
      http.ByteStream.fromBytes(body),
      answer['status'] as int? ?? 0,
      contentLength: body.length,
      request: request,
      headers: headers,
      isRedirect: false,
      reasonPhrase: answer['statusText'] as String?,
    );
  }

  static bool _textual(String type) {
    final lower = type.toLowerCase();
    return lower.startsWith('text/') || lower.contains('json') || lower.contains('xml') || lower.contains('javascript');
  }
}
