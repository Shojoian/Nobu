// The JavaScript side of Kura's module runtime, as the Dart runtime sees it. The module runtime
// (ModuleRuntime/src/flavors/mangayomi-dart.js) puts `__mangayomiDartHost` on the global object:
//
//   sync(key, name, argsJSON)    a helper that answers at once: '{"v": value}' or '{"e": message}'
//   async(key, name, argsJSON)   a helper that answers later (an HTTP request): a promise of the same
//   log(level, text)             the app's log
//
// `key` says which source is calling (its settings, its browser checks). Each source runs in a zone
// that holds its key (see runner.dart), so its callbacks and later steps keep it.
import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

@JS('__mangayomiDartHost.sync')
external JSString _sync(JSString key, JSString name, JSString args);

@JS('__mangayomiDartHost.async')
external JSPromise<JSString> _async(JSString key, JSString name, JSString args);

@JS('__mangayomiDartHost.log')
external void _log(JSString level, JSString text);

/// The zone value that holds the calling source's key.
const sourceKey = #nobuSourceKey;

JSString get _key => ((Zone.current[sourceKey] as String?) ?? '').toJS;

Object? _answer(String json) {
  final answer = jsonDecode(json) as Map;
  if (answer.containsKey('e')) throw Exception(answer['e']);
  return answer['v'];
}

/// Calls a helper of the module runtime that answers at once.
Object? hostSync(String name, List<Object?> args) =>
    _answer(_sync(_key, name.toJS, jsonEncode(args).toJS).toDart);

/// Calls a helper of the module runtime that answers later.
Future<Object?> hostAsync(String name, List<Object?> args) async =>
    _answer((await _async(_key, name.toJS, jsonEncode(args).toJS).toDart).toDart);

void hostLog(String level, String text) {
  try {
    _log(level.toJS, text.toJS);
  } catch (_) {
    // Logging must never break a call.
  }
}
