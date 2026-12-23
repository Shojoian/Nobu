import 'package:antlr4/antlr4.dart';
import 'package:pseudom/src/csslib/CSSLexer.dart';
import 'package:pseudom/src/csslib/CSSParser.dart';
import 'package:pseudom/src/selector/css_selector_group_visitor.dart';
import 'package:pseudom/src/selector/selector_groups.dart';

// Kura: parsed selectors are kept, since sources use the same few for every element of a page.
final Map<String, SelectorGroups> _parsed = {};

SelectorGroups parse(String selector) {
  final known = _parsed[selector];
  if (known != null) return known;
  if (_parsed.length > 512) _parsed.clear();
  return _parsed[selector] = _parse(selector);
}

SelectorGroups _parse(String selector) {
  CSSLexer.checkVersion();
  CSSParser.checkVersion();
  final input = InputStream.fromString(selector);
  final tree = CSSParser(CommonTokenStream(CSSLexer(input))).selectorGroup();
  return SelectorGroups(CSSSelectorGroupVisitor().visit(tree), selector);
}
