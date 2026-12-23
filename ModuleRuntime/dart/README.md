# Runtime for Mangayomi's Dart sources

Mangayomi sources written in Dart (`sourceCodeLanguage` 0 in a Mangayomi index) run in
[d4rt](https://pub.dev/packages/d4rt), a Dart interpreter written in Dart, with Mangayomi's bridge
to its classes and helpers. This package is that, built to JavaScript with dart2js so it runs in the
module runtime's JavaScriptCore context on iOS:

```sh
node build.mjs   # needs the Dart SDK (dart on the PATH, or DART=/path/to/dart)
                 # writes ../../Nobuyomi/ExtensionRuntime/MangayomiDart.js.txt
```

- `web/main.dart` puts `__mangayomiDart` on the global object: `open(code, sourceJSON, key)`,
  `callSync`, `call` (a promise) and `close`. Answers are JSON: `{"v": value}` or `{"e": message}`.
- `lib/src/runner.dart` loads a source and turns each answer into the JSON Mangayomi's
  JavaScript sources give, which `../src/flavors/mangayomi.js` reads.
- `lib/src/bridge/`, `lib/src/model/` and `lib/src/util/` are Mangayomi's d4rt bridge, adapted (see
  NOTICE). HTTP goes through the module runtime (`lib/src/http_client.dart`, `lib/src/host.dart`),
  so requests share the app's cookies and browser checks; unpacking and AES use the runtime's
  JavaScript helpers; Mangayomi's built-in video host readers find no videos.
- `third_party/pseudom` is pseudom 1.0.1 with two changes (see its README): dart2js can't build its
  64-bit token sets, and it keeps parsed selectors.
- `patches/d4rt.mjs` holds Kura's changes to d4rt 0.2.6, applied to a copy of the package at build
  time: an `await` inside a larger `return` expression (`return (await client.get(url)).body;`)
  returned the awaited value instead of the whole expression.

The analyzer versions are pinned to the ones Mangayomi uses, so sources parse the same way.
