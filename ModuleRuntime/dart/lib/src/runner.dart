// One of Mangayomi's Dart sources, running in d4rt: what Mangayomi's DartExtensionService does
// (lib/eval/dart/service.dart, Apache License 2.0), with each answer turned into the plain JSON
// that Mangayomi's JavaScript sources give, so Kura's module runtime reads both alike.
import 'dart:async';

import 'package:d4rt/d4rt.dart';

import 'bridge/registrer.dart';
import 'host.dart';
import 'model/filter.dart';
import 'model/m_chapter.dart';
import 'model/m_manga.dart';
import 'model/m_pages.dart';
import 'model/m_source.dart';
import 'model/source_preference.dart';
import 'util/manga_status.dart';
import 'util/video.dart';

class DartSource {
  DartSource(String code, Map<String, dynamic> meta, this.key) : source = _source(meta) {
    RegistrerBridge.registerBridge(_interpreter, source: source);
    _inZone(() => _interpreter.execute(
      source: code.replaceAll('Client(source)', 'Client()'),
      positionalArgs: [source],
    ));
  }

  final D4rt _interpreter = D4rt();
  final MSource source;

  /// The module runtime's name for this source, which its helpers get with each call.
  final String key;

  T _inZone<T>(T Function() body) => runZoned(body, zoneValues: {sourceKey: key});

  static MSource _source(Map<String, dynamic> meta) => MSource(
    id: meta['id'] is int ? meta['id'] as int : int.tryParse('${meta['id']}'),
    name: meta['name']?.toString(),
    baseUrl: meta['baseUrl']?.toString(),
    lang: meta['lang']?.toString(),
    isFullData: meta['isFullData'] == true,
    hasCloudflare: meta['hasCloudflare'] == true,
    dateFormat: meta['dateFormat']?.toString() ?? '',
    dateFormatLocale: meta['dateFormatLocale']?.toString() ?? '',
    apiUrl: meta['apiUrl']?.toString() ?? '',
    additionalParams: meta['additionalParams']?.toString() ?? '',
    notes: meta['notes']?.toString() ?? '',
  );

  dynamic _invoke(String name, List<Object?> args) => _native(_interpreter.invoke(name, args));

  /// The answers a source gives at once.
  Object? callSync(String method, List<dynamic> args) => _inZone(() => _callSync(method, args));

  Object? _callSync(String method, List<dynamic> args) {
    switch (method) {
      case 'supportsLatest':
        try {
          return _invoke('supportsLatest', []) as bool? ?? true;
        } catch (_) {
          return true;
        }
      case 'headers':
        try {
          return _stringMap(_invoke('headers', []));
        } catch (_) {
          try {
            return _stringMap(_invoke('getHeader', [source.baseUrl]));
          } catch (_) {
            return <String, String>{};
          }
        }
      case 'baseUrl':
        try {
          final value = _invoke('baseUrl', [])?.toString();
          return value == null || value.isEmpty ? source.baseUrl : value;
        } catch (_) {
          return source.baseUrl;
        }
      case 'getFilterList':
        final list = _invoke('getFilterList', []);
        return filterValuesListToJson(_unwrapFilters(list is List ? list : const []));
      case 'getSourcePreferences':
        final list = _invoke('getSourcePreferences', []);
        return (list is List ? list : const [])
            .map(_native)
            .whereType<SourcePreference>()
            .map((p) => p.toJson())
            .toList();
      default:
        throw UnsupportedError('Dart sources have no $method.');
    }
  }

  /// The answers a source gives later.
  Future<Object?> call(String method, List<dynamic> args) => _inZone(() => _call(method, args));

  Future<Object?> _call(String method, List<dynamic> args) async {
    switch (method) {
      case 'getPopular':
      case 'getLatestUpdates':
        return _pages(await _invoke(method, [args[0] as int]));
      case 'search':
        final filters = fromJsonFilterValuesToList((args[2] as List?) ?? const []);
        return _pages(await _invoke('search', [args[0]?.toString() ?? '', args[1] as int, FilterList(filters)]));
      case 'getDetail':
        return _manga(_native(await _invoke('getDetail', [args[0].toString()])));
      case 'getPageList':
        final list = _native(await _invoke('getPageList', [args[0].toString()]));
        return (list as List? ?? const []).map((page) {
          final value = _native(page);
          if (value is Map) {
            return {
              'url': value['url']?.toString() ?? '',
              if (value['headers'] is Map) 'headers': _stringMap(value['headers']),
            };
          }
          return value?.toString() ?? '';
        }).toList();
      case 'getVideoList':
        final list = _native(await _invoke('getVideoList', [args[0].toString()]));
        return (list as List? ?? const []).map(_native).whereType<Video>().map((v) => v.toJson()).toList();
      case 'getHtmlContent':
        return (await _invoke('getHtmlContent', [args[0]?.toString() ?? '', args[1]?.toString() ?? '']))?.toString() ?? '';
      case 'cleanHtmlContent':
        return (await _invoke('cleanHtmlContent', [args[0]?.toString() ?? '']))?.toString() ?? '';
      default:
        throw UnsupportedError('Dart sources have no $method.');
    }
  }

  static Object? _native(Object? value) => value is BridgedInstance ? value.nativeObject : value;

  static Map<String, String> _stringMap(Object? value) {
    final map = _native(value);
    if (map is! Map) return {};
    return map.map((key, value) => MapEntry(key.toString(), value?.toString() ?? ''));
  }

  static List _unwrapFilters(List filters) => filters.map((raw) {
    final e = _native(raw);
    if (e is SelectFilter) return SelectFilter(e.type, e.name, e.state, _unwrapFilters(e.values), e.typeName);
    if (e is SortFilter) return SortFilter(e.type, e.name, e.state, _unwrapFilters(e.values), e.typeName);
    if (e is GroupFilter) return GroupFilter(e.type, e.name, _unwrapFilters(e.state), e.typeName);
    return e;
  }).toList();

  static int _status(Status? status) => switch (status) {
    Status.ongoing => 0,
    Status.completed => 1,
    Status.onHiatus => 2,
    Status.canceled => 3,
    Status.publishingFinished => 4,
    _ => 5,
  };

  static Map<String, Object?> _pages(Object? raw) {
    final pages = _native(raw);
    if (pages is! MPages) return {'list': [], 'hasNextPage': false};
    return {
      'list': pages.list.map(_native).whereType<MManga>().map((m) => {
        'name': m.name,
        'link': m.link,
        'imageUrl': m.imageUrl,
      }).toList(),
      'hasNextPage': pages.hasNextPage,
    };
  }

  static Map<String, Object?> _manga(Object? raw) {
    if (raw is! MManga) return {};
    return {
      'name': raw.name,
      'link': raw.link,
      'imageUrl': raw.imageUrl,
      'description': raw.description,
      'author': raw.author,
      'artist': raw.artist,
      'status': _status(raw.status),
      'genre': raw.genre ?? [],
      'chapters': (raw.chapters ?? []).map(_native).whereType<MChapter>().map((c) => c.toJson()).toList(),
    };
  }
}
