import 'package:base_cod_view/languages/all.dart' show allLanguages;
import 'package:base_cod_view/languages/language/languages.dart';
import 'package:base_cod_view/languages/plaintext.dart';
import 'package:collection/collection.dart' show IterableExtension;

import 'tools/mode.dart';
import 'tools/node.dart';
import 'tools/result.dart';

export 'tools/mode.dart';
export 'tools/node.dart';
export 'tools/result.dart';

/// Thrown internally when a mode's [Mode.illegal] pattern matches.
class _IllegalLexeme implements Exception {
  final String message;

  const _IllegalLexeme(this.message);

  @override
  String toString() => message;
}

/// Main syntax highlighter class for code highlighting with customizable styles.
///
/// Register one or more languages with [registerLanguage] (or all of them with
/// [registerAllLanguages]), then call [parse] to turn source code into a tree
/// of [Node]s that can be rendered as HTML or as a Flutter [TextSpan].
///
/// Example usage:
/// ```dart
/// final highlight = Highlight()..registerLanguage(Languages.dart, dart);
/// final result = highlight.parse(
///   source: 'void main() {}',
///   language: Languages.dart,
/// );
/// final html = result.toHtml();
/// final span = result.toTextSpan();
/// ```
class Highlight {
  final _languages = <Languages, Mode>{};
  Mode? _languageMode;

  bool _hasClass(String? className) =>
      className != null && className.isNotEmpty;

  List<Mode> _expandMode(Mode mode) {
    if (mode.variants != null && mode.cachedVariants == null) {
      mode.cachedVariants = mode.variants!.map((variant) {
        if (variant == null) return Mode();
        if (variant.ref != null) {
          variant = _languageMode!.refs![variant.ref!]!;
        }
        return Mode.inherit(mode, variant)..variants = null;
      }).toList();
    }
    return mode.cachedVariants ??
        (mode.endsWithParent == true ? [Mode.inherit(mode)] : [mode]);
  }

  RegExp _langRe(String value) {
    return RegExp(
      value,
      multiLine: true,
      caseSensitive: _languageMode!.caseInsensitive != true,
    );
  }

  String _joinRe(List<String?> regexps, String separator) {
    const backreferenceRe = r'\[(?:[^\\\]]|\\.)*\]|\(\??|\\([1-9][0-9]*)|\\.';
    var numCaptures = 0;
    var ret = '';
    for (var i = 0; i < regexps.length; i++) {
      var offset = numCaptures;
      var re = regexps[i]!;
      if (i > 0) {
        ret += separator;
      }

      while (re.isNotEmpty) {
        var match = RegExp(backreferenceRe).firstMatch(re);
        if (match == null) {
          ret += re;
          break;
        }
        ret += re.substring(0, match.start);
        re = re.substring(match.start + match[0]!.length);
        if (match[0]![0] == '\\' && match[1] != null) {
          ret += '\\${int.parse(match[1]!) + offset}';
        } else {
          ret += match[0]!;
          if (match[0] == '(') {
            numCaptures++;
          }
        }
      }
    }
    return ret;
  }

  void _compileMode(Mode mode, [Mode? parent]) {
    if (mode.compiled == true) return;
    mode.compiled = true;

    mode.keywords = mode.keywords ?? mode.beginKeywords;

    if (mode.keywords != null) {
      final compiledKeywords = <String, dynamic>{};

      void flatten(String className, String? str) {
        if (_languageMode!.caseInsensitive == true) {
          str = str!.toLowerCase();
        }
        for (final kw in str!.split(' ')) {
          if (kw.isEmpty) continue;
          final pair = kw.split('|');
          // Keyword format is `word` or `word|relevance`. Some grammars
          // contain a literal `|` token, so never assume the weight parses.
          final weight = pair.length > 1 ? int.tryParse(pair[1]) ?? 1 : 1;
          if (pair[0].isEmpty) continue;
          compiledKeywords[pair[0]] = [className, weight];
        }
      }

      final keywords = mode.keywords;
      if (keywords is String) {
        flatten('keyword', keywords);
      } else if (keywords is Map) {
        keywords.forEach((key, value) => flatten('$key', '$value'));
      }
      mode.keywords = compiledKeywords;
    }

    mode.lexemesRe = _langRe(mode.lexemes ?? r'\w+');

    if (parent != null) {
      if (mode.beginKeywords != null) {
        mode.begin = '\\b(${mode.beginKeywords!.split(' ').join('|')})\\b';
      }
      mode.begin ??= r'\B|\b';
      mode.beginRe = _langRe(mode.begin!);
      if (mode.endSameAsBegin == true) mode.end = mode.begin;
      if (mode.end == null && mode.endsWithParent != true) mode.end = r'\B|\b';
      if (mode.end != null) mode.endRe = _langRe(mode.end!);
      mode.terminatorEnd = mode.end ?? '';
      if (mode.endsWithParent == true && parent.terminatorEnd != null) {
        mode.terminatorEnd =
            mode.terminatorEnd! +
            (mode.end != null ? '|' : '') +
            parent.terminatorEnd!;
      }
    }
    if (mode.illegal != null) mode.illegalRe = _langRe(mode.illegal!);
    mode.relevance ??= 1;
    mode.contains ??= [];

    Mode? pointToRef(Mode? m) {
      if (m?.ref != null) {
        return _languageMode!.refs![m!.ref!];
      }
      return m;
    }

    mode.contains = mode.contains!.map(pointToRef).toList();
    if (mode.variants != null) {
      mode.variants = mode.variants!.map(pointToRef).toList();
    }
    if (mode.starts != null) {
      mode.starts = pointToRef(mode.starts);
    }

    final contains = <Mode>[];
    for (final c in mode.contains!) {
      if (c == null) continue;
      contains.addAll(_expandMode(c.self == true ? mode : c));
    }

    mode.contains = contains;
    for (final c in contains) {
      _compileMode(c, mode);
    }

    if (mode.starts != null) {
      _compileMode(mode.starts!, parent);
    }

    final terminators = <String>[
      for (final c in mode.contains!)
        if (c != null)
          c.beginKeywords != null ? '\\.?(?:${c.begin})\\.?' : c.begin!,
      if (mode.terminatorEnd != null && mode.terminatorEnd!.isNotEmpty)
        mode.terminatorEnd!,
      if (mode.illegal != null && mode.illegal!.isNotEmpty) mode.illegal!,
    ];

    mode.terminators = terminators.isNotEmpty
        ? _langRe(_joinRe(terminators, '|'))
        : null;
  }

  List<Node>? _buildSpan(
    String? className,
    List<Node>? insideSpan, {
    bool noPrefix = false,
  }) {
    if (!_hasClass(className)) return insideSpan;

    return [
      Node(noPrefix: noPrefix, className: className, children: insideSpan),
    ];
  }

  bool _testRe(RegExp? re, String lexeme) {
    if (re == null) return false;
    final match = re.firstMatch(lexeme);
    return match != null && match.start == 0;
  }

  /// Like [_testRe], but matches [re] against [source] starting at [start].
  ///
  /// This keeps look-ahead patterns (e.g. `key(?=\s*=)`) working, because the
  /// lexeme reported by the terminator regex only contains the consumed part.
  bool _testReAt(RegExp? re, String source, int start) {
    if (re == null) return false;
    final match = re.allMatches(source, start).firstOrNull;
    return match != null && match.start == start;
  }

  RegExp _escapeRe(String value) {
    return RegExp(
      value.replaceAll(RegExp(r'[-\/\\^$*+?.()|[\]{}]'), r'\$&'),
      multiLine: true,
    );
  }

  Mode? _subMode(String lexeme, Mode mode, [String? source, int? index]) {
    for (final subMode in mode.contains!) {
      if (subMode == null) continue;
      final fromLexeme = _testRe(subMode.beginRe, lexeme);
      final fromSource =
          source != null &&
          index != null &&
          _testReAt(subMode.beginRe, source, index);
      if (fromLexeme || fromSource) {
        if (subMode.endSameAsBegin == true) {
          final begin = fromSource
              ? subMode.beginRe!.allMatches(source, index).first[0]!
              : subMode.beginRe!.firstMatch(lexeme)![0]!;
          subMode.endRe = _escapeRe(begin);
        }
        return subMode;
      }
    }
    return null;
  }

  Mode? _endOfMode(Mode mode, String lexeme) {
    if (_testRe(mode.endRe, lexeme)) {
      while (mode.endsParent == true && mode.parent != null) {
        mode = mode.parent!;
      }
      return mode;
    }
    if (mode.endsWithParent == true && mode.parent != null) {
      return _endOfMode(mode.parent!, lexeme);
    }
    return null;
  }

  void _addNodes(List<Node> nodes, List<Node> result) {
    for (final node in nodes) {
      if (result.isEmpty ||
          result.last.children != null ||
          node.className != null) {
        result.add(node);
      } else {
        result.last.value = (result.last.value ?? '') + (node.value ?? '');
      }
    }
  }

  void _addText(String? text, List<Node> result) {
    if (text == null || text.isEmpty) return;
    _addNodes([Node(value: text)], result);
  }

  /// Parses [source] and returns a highlight [Result] containing the relevance
  /// score, language and syntax tree.
  ///
  /// Use [Result.toHtml] for HTML output or [Result.toTextSpan] for Flutter.
  ///
  /// [language] selects the grammar to use. It can be omitted when
  /// [autoDetection] is `true`, or set to [Languages.all], in which case the
  /// best matching registered language is detected automatically.
  /// Auto-detection only considers languages registered on this instance.
  ///
  /// Throws an [ArgumentError] if [language] is `null` and [autoDetection] is
  /// `false`.
  ///
  /// Example:
  /// ```dart
  /// final result = highlight.parse(
  ///   source: 'void main() { }',
  ///   language: Languages.dart,
  /// );
  /// ```
  Result parse({
    required String source,
    Languages? language,
    bool autoDetection = false,
  }) {
    if (language == null || language == Languages.all) {
      if (autoDetection || language == Languages.all) {
        return _parseAuto(source);
      }
      throw ArgumentError.notNull('language');
    }
    return _parse(source, language: language);
  }

  Result _parse(
    String source, {
    required Languages language,
    bool ignoreIllegals = false,
    Mode? continuation,
  }) {
    final langMode = _languageMode = _getLanguage(language) ?? plaintext;

    dynamic keywordMatch0(Mode mode, RegExpMatch match) {
      final matchStr = langMode.caseInsensitive == true
          ? match[0]!.toLowerCase()
          : match[0];
      return mode.keywords[matchStr];
    }

    _compileMode(_languageMode!);

    var top = continuation ?? _languageMode!;
    final continuations = <Languages, Mode>{};
    final children = <Node>[];
    var currentChildren = children;
    final stack = <List<Node>>[];

    void pop() {
      currentChildren = stack.isEmpty ? children : stack.removeLast();
    }

    for (Mode? m = top; m != null && m != _languageMode; m = m.parent) {
      if (_hasClass(m.className)) {
        currentChildren.add(Node(className: m.className, children: []));
        stack.add(currentChildren);
        currentChildren = currentChildren.last.children!;
      }
    }

    var modeBuffer = '';
    var relevance = 0;

    bool isIllegal(String lexeme, Mode? mode) {
      return !ignoreIllegals && _testRe(mode?.illegalRe, lexeme);
    }

    void startNewMode(Mode mode) {
      if (_hasClass(mode.className)) {
        currentChildren.add(Node(className: mode.className, children: []));
        stack.add(currentChildren);
        currentChildren = currentChildren.last.children!;
      }
      top = Mode.inherit(mode)..parent = top;
    }

    List<Node> processKeywords() {
      if (modeBuffer.isEmpty) return [];
      if (top.keywords == null) return [Node(value: modeBuffer)];

      final result = <Node>[];
      var lastIndex = 0;

      for (final match in top.lexemesRe!.allMatches(modeBuffer)) {
        _addText(modeBuffer.substring(lastIndex, match.start), result);
        final keywordMatch = keywordMatch0(top, match);
        if (keywordMatch != null) {
          relevance += keywordMatch[1] as int;
          _addNodes(
            _buildSpan(keywordMatch[0], [Node(value: match[0])])!,
            result,
          );
        } else {
          _addText(match[0], result);
        }
        lastIndex = match.start + match[0]!.length;
      }

      _addText(modeBuffer.substring(lastIndex), result);
      return result;
    }

    List<Node>? processSubLanguage() {
      final subLanguages = top.subLanguage!;
      final explicit = subLanguages.length == 1;
      final subLanguage = explicit ? subLanguages.first : null;
      if (subLanguage != null && _getLanguage(subLanguage) == null) {
        return [Node(value: modeBuffer)];
      }

      final result = explicit
          ? _parse(
              modeBuffer,
              language: subLanguage!,
              ignoreIllegals: true,
              continuation: continuations[subLanguage],
            )
          : _parseAuto(
              modeBuffer,
              languageSubset: subLanguages.isNotEmpty ? subLanguages : null,
            );

      if (top.relevance! > 0) {
        relevance += result.relevance!;
      }
      if (explicit && result.top != null) {
        continuations[subLanguage!] = result.top!;
      }
      return _buildSpan(
        result.language == null ? null : 'language-${result.language!.name}',
        result.nodes,
        noPrefix: true,
      );
    }

    void processBuffer() {
      _addNodes(
        top.subLanguage != null ? processSubLanguage()! : processKeywords(),
        currentChildren,
      );
      modeBuffer = '';
    }

    int processLexeme(
      String buffer, [
      String? lexeme,
      String? source,
      int? index,
    ]) {
      modeBuffer += buffer;

      if (lexeme == null) {
        processBuffer();
        return 0;
      }

      final newMode = _subMode(lexeme, top, source, index);

      if (newMode != null) {
        if (newMode.skip == true) {
          modeBuffer += lexeme;
        } else {
          if (newMode.excludeBegin == true) {
            modeBuffer += lexeme;
          }
          processBuffer();
          if (newMode.returnBegin != true && newMode.excludeBegin != true) {
            modeBuffer = lexeme;
          }
        }
        startNewMode(newMode);
        return newMode.returnBegin == true ? 0 : lexeme.length;
      }

      final endMode = _endOfMode(top, lexeme);
      if (endMode != null) {
        final origin = top;
        if (origin.skip == true) {
          modeBuffer += lexeme;
        } else {
          if (!(origin.returnEnd == true || origin.excludeEnd == true)) {
            modeBuffer += lexeme;
          }
          processBuffer();
          if (origin.excludeEnd == true) {
            modeBuffer = lexeme;
          }
        }
        do {
          if (_hasClass(top.className)) {
            pop();
          }
          if (top.skip != true && top.subLanguage == null) {
            relevance += top.relevance!;
          }
          top = top.parent!;
        } while (top != endMode.parent);
        if (endMode.starts != null) {
          if (endMode.endSameAsBegin == true) {
            endMode.starts!.endRe = endMode.endRe;
          }
          startNewMode(endMode.starts!);
        }
        return origin.returnEnd == true ? 0 : lexeme.length;
      }

      if (isIllegal(lexeme, top)) {
        throw _IllegalLexeme(
          'Illegal lexeme "$lexeme" for mode "${top.className ?? '<unnamed>'}"',
        );
      }

      modeBuffer += lexeme;
      return lexeme.isEmpty ? 1 : lexeme.length;
    }

    try {
      var index = 0;
      while (true) {
        final match = top.terminators?.allMatches(source, index).firstOrNull;
        if (match == null) break;

        final count = processLexeme(
          source.substring(index, match.start),
          match[0],
          source,
          match.start,
        );
        index = count + match.start;
      }
      processLexeme(source.substring(index));
      for (Mode? m = top; m?.parent != null; m = m.parent) {
        if (_hasClass(m!.className)) {
          pop();
        }
      }
      return Result(
        language: language,
        relevance: relevance,
        nodes: currentChildren,
        top: top,
      );
    } on _IllegalLexeme {
      return Result(
        language: language,
        relevance: 0,
        nodes: [Node(value: source)],
      );
    }
  }

  Mode? _getLanguage(Languages language) => _languages[language];

  /// Registers a single programming language with its highlighting rules.
  ///
  /// The [name] parameter identifies the language (e.g., [Languages.dart])
  /// and [languageMode] contains the syntax rules for highlighting.
  ///
  /// Parameters:
  ///   - [name]: The language identifier
  ///   - [languageMode]: The syntax highlighting mode/rules for the language
  void registerLanguage(Languages name, Mode languageMode) {
    _languages[name] = languageMode;
  }

  /// Registers multiple programming languages at once.
  ///
  /// This is a convenience method for registering several languages
  /// in a single call.
  ///
  /// Parameters:
  ///   - [languages]: A map of language identifiers to their highlighting modes
  void registerLanguages(Map<Languages, Mode> languages) {
    languages.forEach(registerLanguage);
  }

  /// Registers every language from [allLanguages] that has a matching
  /// [Languages] value.
  ///
  /// Handy for auto-detection, where all candidate languages must be
  /// registered beforehand.
  void registerAllLanguages() {
    for (final entry in allLanguages.entries) {
      final normalized = entry.key.replaceAll('-', '').toLowerCase();
      final language = Languages.values.firstWhereOrNull(
        (l) => l.name.toLowerCase() == normalized,
      );
      if (language != null) {
        _languages[language] = entry.value;
      }
    }
  }

  Result _parseAuto(String source, {List<Languages>? languageSubset}) {
    final languages = languageSubset ?? _languages.keys.toList();
    var result = Result(relevance: 0, nodes: [Node(value: source)]);
    var secondBest = result;

    for (final language in languages) {
      final lang = _getLanguage(language);
      // Unregistered or non-detectable languages are simply skipped; they
      // must not abort the search for the remaining candidates.
      if (lang == null || lang.disableAutodetect == true) continue;

      final current = _parse(source, language: language);
      current.language = language;
      if (current.relevance! > secondBest.relevance!) {
        secondBest = current;
      }
      if (current.relevance! > result.relevance!) {
        secondBest = result;
        result = current;
      }
    }
    if (secondBest.language != null) {
      result.secondBest = secondBest;
    }
    return result;
  }
}
