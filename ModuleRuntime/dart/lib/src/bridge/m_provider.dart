// From Mangayomi (lib/eval/dart/bridge/m_provider.dart, Apache License 2.0). Changes: the
// settings, JavaScript, web view and logging functions go to Kura's module runtime, and the
// built-in video host readers, which Kura doesn't have, find no videos.
import 'package:d4rt/d4rt.dart';
import 'package:nobu_mangayomi_dart/src/host.dart';
import 'package:nobu_mangayomi_dart/src/model/filter.dart';
import 'package:nobu_mangayomi_dart/src/model/m_bridge.dart';
import 'package:nobu_mangayomi_dart/src/model/m_provider.dart';
import 'package:nobu_mangayomi_dart/src/util/string_extensions.dart';
import 'package:nobu_mangayomi_dart/src/util/video.dart';

/// The video host readers Mangayomi has built in, by the name sources call them.
const videoHostReaders = [
  'sibnetExtractor', 'myTvExtractor', 'okruExtractor', 'voeExtractor', 'vidBomExtractor',
  'streamlareExtractor', 'sendVidExtractor', 'yourUploadExtractor', 'quarkVideosExtractor',
  'ucVideosExtractor', 'gogoCdnExtractor', 'doodExtractor', 'streamTapeExtractor',
  'mp4UploadExtractor', 'streamWishExtractor', 'filemoonExtractor',
];

/// Cloud-drive file listers Mangayomi has built in.
const fileListers = ['quarkFilesExtractor', 'ucFilesExtractor'];

class MProviderBridged {
  final mProviderBridged = BridgedClass(
    nativeType: MProvider,
    name: 'MProvider',
    constructors: {
      '': (visitor, positionalArgs, namedArgs) {
        return MProvider;
      },
    },
    getters: {
      'supportsLatest': (visitor, target) =>
          (target as MProvider).supportsLatest,
      'baseUrl': (visitor, target) => (target as MProvider).baseUrl,
      'headers': (visitor, target) => (target as MProvider).headers,
    },
    methods: {
      'getLatestUpdates': (visitor, target, positionalArgs, namedArgs) =>
          (target as MProvider).getLatestUpdates(positionalArgs[0] as int),
      'getPopular': (visitor, target, positionalArgs, namedArgs) =>
          (target as MProvider).getPopular(positionalArgs[0] as int),
      'getVideoList': (visitor, target, positionalArgs, namedArgs) =>
          (target as MProvider).getVideoList(positionalArgs[0] as String),
      'search': (visitor, target, positionalArgs, namedArgs) =>
          (target as MProvider).search(
            positionalArgs[0] as String,
            positionalArgs[1] as int,
            positionalArgs[2] as FilterList,
          ),
      'getDetail': (visitor, target, positionalArgs, namedArgs) =>
          (target as MProvider).getDetail(positionalArgs[0] as String),
      'getPageList': (visitor, target, positionalArgs, namedArgs) =>
          (target as MProvider).getPageList(positionalArgs[0] as String),
      'cleanHtmlContent': (visitor, target, positionalArgs, namedArgs) =>
          (target as MProvider).cleanHtmlContent(positionalArgs[0] as String),
      'getHtmlContent': (visitor, target, positionalArgs, namedArgs) =>
          (target as MProvider).getHtmlContent(
            positionalArgs[0] as String,
            positionalArgs[1] as String,
          ),
      'getFilterList': (visitor, target, positionalArgs, namedArgs) =>
          (target as MProvider).getFilterList(),
      'getSourcePreferences': (visitor, target, positionalArgs, namedArgs) =>
          (target as MProvider).getSourcePreferences(),
    },
  );

  void registerBridgedClasses(D4rt interpreter) {
    interpreter.registerBridgedClass(
      mProviderBridged,
      'package:mangayomi/bridge_lib.dart',
    );
    void function(String name, Object? Function(List<Object?> args, Map<String, Object?> named) body) {
      interpreter.registertopLevelFunction(
        name,
        (visitor, positionalArgs, namedArgs, _) => body(positionalArgs, namedArgs),
      );
    }

    String text(List<Object?> args, int i) => args.length > i && args[i] != null ? args[i].toString() : '';

    function('getPreferenceValue', (args, _) => hostSync('getPreferenceValue', [text(args, 1)]));
    function('getPrefStringValue', (args, _) => hostSync('getPrefStringValue', [text(args, 1), args.length > 2 ? args[2] : null]));
    function('setPrefStringValue', (args, _) => hostSync('setPrefStringValue', [text(args, 1), args.length > 2 ? args[2] : null]));
    function('cryptoHandler', (args, _) => MBridge.cryptoHandler(text(args, 0), text(args, 1), text(args, 2), args.length > 3 && args[3] == true));
    function('encryptAESCryptoJS', (args, _) => MBridge.encryptAESCryptoJS(text(args, 0), text(args, 1)));
    function('decryptAESCryptoJS', (args, _) => MBridge.decryptAESCryptoJS(text(args, 0), text(args, 1)));
    function('decryptAESGCM', (args, _) => MBridge.decryptAESGCM(text(args, 0), text(args, 1), text(args, 2), text(args, 3)));
    function('deobfuscateJsPassword', (args, _) => MBridge.deobfuscateJsPassword(text(args, 0)));
    for (final name in videoHostReaders) {
      function(name, (args, _) {
        hostLog('warning', "A video host this source reads with $name isn't supported.");
        return Future<List<Video>>.value(<Video>[]);
      });
    }
    for (final name in fileListers) {
      function(name, (args, _) => Future<List<Map<String, String>>>.value(<Map<String, String>>[]));
    }
    function('substringAfter', (args, _) => MBridge.substringAfter(text(args, 0), text(args, 1)));
    function('substringBefore', (args, _) => MBridge.substringBefore(text(args, 0), text(args, 1)));
    function('substringBeforeLast', (args, _) => MBridge.substringBeforeLast(text(args, 0), text(args, 1)));
    function('substringAfterLast', (args, _) => MBridge.substringAfterLast(text(args, 0), text(args, 1)));
    function('getMapValue', (args, named) => MBridge.getMapValue(text(args, 0), text(args, 1), named.get<bool?>('encode') ?? false));
    function('parseStatus', (args, _) => MBridge.parseStatus(text(args, 0), args[1] as List));
    function('parseDates', (args, _) => MBridge.parseDates(args[0] as List, text(args, 1), text(args, 2)));
    function('xpath', (args, _) => MBridge.xpath(text(args, 0), text(args, 1)));
    function('unpackJs', (args, _) => MBridge.unpackJs(text(args, 0)));
    function('unpackJsAndCombine', (args, _) => MBridge.unpackJsAndCombine(text(args, 0)));
    function('evalJs', (args, _) => hostAsync('evalJs', [text(args, 0)]).then((value) => value?.toString() ?? ''));
    function('evalJsSync', (args, _) => hostSync('evalJs', [text(args, 0)])?.toString() ?? '');
    function('regExp', (args, _) => MBridge.regExp(text(args, 0), text(args, 1), text(args, 2), args[3] as int, args[4] as int));
    function('sortMapList', (args, _) => MBridge.sortMapList(args[0] as List, text(args, 1), args[2] as int));
    function('parseHtml', (args, _) => MBridge.parsHtml(text(args, 0)));
    function('getUrlWithoutDomain', (args, _) => text(args, 0).getUrlWithoutDomain);
    function('evaluateJavascriptViaWebview', (args, _) =>
        Future<String>.error(Exception("evaluateJavascriptViaWebview isn't supported in Kura.")));
    function('print', (args, _) {
      hostLog('info', args.isEmpty ? '' : '${args[0]}');
      return null;
    });
  }
}
