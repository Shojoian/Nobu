import 'package:d4rt/d4rt.dart';
import 'package:nobu_mangayomi_dart/src/bridge/document.dart';
import 'package:nobu_mangayomi_dart/src/bridge/element.dart';
import 'package:nobu_mangayomi_dart/src/bridge/filter.dart';
import 'package:nobu_mangayomi_dart/src/bridge/http.dart';
import 'package:nobu_mangayomi_dart/src/bridge/m_chapter.dart';
import 'package:nobu_mangayomi_dart/src/bridge/m_manga.dart';
import 'package:nobu_mangayomi_dart/src/bridge/m_pages.dart';
import 'package:nobu_mangayomi_dart/src/bridge/m_provider.dart';
import 'package:nobu_mangayomi_dart/src/bridge/m_source.dart';
import 'package:nobu_mangayomi_dart/src/bridge/m_status.dart';
import 'package:nobu_mangayomi_dart/src/bridge/m_track.dart';
import 'package:nobu_mangayomi_dart/src/bridge/m_video.dart';
import 'package:nobu_mangayomi_dart/src/bridge/source_preference.dart';
import 'package:nobu_mangayomi_dart/src/model/m_source.dart';

class RegistrerBridge {
  static void registerBridge(D4rt interpreter, {MSource? source}) {
    MDocumentBridge().registerBridgedClasses(interpreter);
    MElementBridge().registerBridgedClasses(interpreter);
    FilterBridge().registerBridgedClasses(interpreter);
    HttpBridge(source: source).registerBridgedClasses(interpreter);
    MMangaBridge().registerBridgedClasses(interpreter);
    MChapterBridge().registerBridgedClasses(interpreter);
    MPagesBridge().registerBridgedClasses(interpreter);
    MProviderBridged().registerBridgedClasses(interpreter);
    MSourceBridge().registerBridgedClasses(interpreter);
    MStatusBridge().registerBridgedEnum(interpreter);
    MTrackBridge().registerBridgedClasses(interpreter);
    MVideoBridge().registerBridgedClasses(interpreter);
    SourcePreferenceBridge().registerBridgedClasses(interpreter);
  }
}
