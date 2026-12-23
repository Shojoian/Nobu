// The entry point dart2js builds into Nobuyomi/ExtensionRuntime/MangayomiDart.js.txt. It puts
// `__mangayomiDart` on the global object for ModuleRuntime/src/flavors/mangayomi-dart.js:
//
//   open(code, sourceJSON, key)          loads a source; answers its number
//   callSync(number, method, argsJSON)   '{"v": answer}' or '{"e": message}'
//   call(number, method, argsJSON)       a promise of the same
//   close(number)
import 'dart:convert';
import 'dart:js_interop';

import 'package:nobu_mangayomi_dart/src/runner.dart';

@JS()
extension type _Api._(JSObject _) implements JSObject {
  external factory _Api({JSFunction open, JSFunction callSync, JSFunction call, JSFunction close});
}

@JS('globalThis.__mangayomiDart')
external set _api(_Api value);

final _sources = <int, DartSource>{};
var _next = 1;

String _ok(Object? value) => jsonEncode({'v': value});
String _failed(Object error) => jsonEncode({'e': error.toString().replaceFirst(RegExp(r'^Exception: '), '')});

void main() {
  _api = _Api(
    open: ((JSString code, JSString meta, JSString key) {
      try {
        final source = DartSource(code.toDart, (jsonDecode(meta.toDart) as Map).cast<String, dynamic>(), key.toDart);
        _sources[_next] = source;
        return _ok(_next++).toJS;
      } catch (error) {
        return _failed(error).toJS;
      }
    }).toJS,
    callSync: ((JSNumber id, JSString method, JSString args) {
      try {
        final source = _sources[id.toDartInt];
        if (source == null) throw StateError('The source is closed.');
        return _ok(source.callSync(method.toDart, jsonDecode(args.toDart) as List)).toJS;
      } catch (error) {
        return _failed(error).toJS;
      }
    }).toJS,
    call: ((JSNumber id, JSString method, JSString args) {
      Future<String> run() async {
        try {
          final source = _sources[id.toDartInt];
          if (source == null) throw StateError('The source is closed.');
          return _ok(await source.call(method.toDart, jsonDecode(args.toDart) as List));
        } catch (error) {
          return _failed(error);
        }
      }

      return run().then((value) => value.toJS).toJS;
    }).toJS,
    close: ((JSNumber id) {
      _sources.remove(id.toDartInt);
    }).toJS,
  );
}
