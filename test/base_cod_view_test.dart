import 'package:base_cod_view/base_code_view.dart';
import 'package:flutter_test/flutter_test.dart';

/// Returns every leaf [TextSpan] in tree order.
List<TextSpan> flattenSpans(TextSpan span) {
  final spans = <TextSpan>[];
  void visit(InlineSpan node) {
    if (node is! TextSpan) return;
    if (node.text != null) spans.add(node);
    for (final child in node.children ?? const <InlineSpan>[]) {
      visit(child);
    }
  }

  visit(span);
  return spans;
}

/// Finds the style applied to the first span whose text equals [text].
TextStyle? styleOf(TextSpan root, String text) {
  for (final span in flattenSpans(root)) {
    if (span.text == text) return span.style;
  }
  return null;
}

Highlight dartHighlighter() =>
    Highlight()..registerLanguage(Languages.dart, dart);

const dartSample = '''void main() {
  // greet
  print('Hello, World!');
  int sum = 1 + 2;
}''';

void main() {
  group('Highlight basics', () {
    test('highlights keywords, strings, numbers and comments', () {
      final result = dartHighlighter().parse(
        source: dartSample,
        language: Languages.dart,
      );
      final html = result.toHtml();

      expect(html, contains('<span class="hljs-keyword">void</span>'));
      expect(html, contains('<span class="hljs-built_in">print</span>'));
      expect(html, contains('<span class="hljs-comment">// greet</span>'));
      expect(
        html,
        contains('<span class="hljs-string">\'Hello, World!\'</span>'),
      );
      expect(html, contains('<span class="hljs-number">1</span>'));
      expect(result.language, Languages.dart);
      expect(result.relevance, greaterThan(0));
    });

    test('reports the parsed language', () {
      final result = dartHighlighter().parse(
        source: 'final x = 1;',
        language: Languages.dart,
      );
      expect(result.language, Languages.dart);
    });

    test('falls back to plaintext for unregistered languages', () {
      final highlight = Highlight();
      final result = highlight.parse(
        source: 'void main() { print(1); }',
        language: Languages.dart,
      );
      expect(result.toHtml(), 'void main() { print(1); }');
      expect(result.toTextSpan().toPlainText(), 'void main() { print(1); }');
    });

    test('escapes HTML special characters', () {
      final result = Highlight()
          .registerWith(Languages.plaintext, plaintext)
          .parse(
            source: '<script>a && b > c</script>',
            language: Languages.plaintext,
          );
      expect(
        result.toHtml(),
        '&lt;script&gt;a &amp;&amp; b &gt; c&lt;/script&gt;',
      );
    });

    test('throws when language is missing and autoDetection is off', () {
      expect(() => Highlight().parse(source: 'x'), throwsArgumentError);
    });

    test('handles empty source', () {
      final result = dartHighlighter().parse(
        source: '',
        language: Languages.dart,
      );
      expect(result.toHtml(), isEmpty);
      expect(result.toTextSpan().toPlainText(), isEmpty);
    });

    test('keeps the exact source text in the node tree', () {
      for (final source in [
        dartSample,
        'final s = "a < b && c > d";',
        '/* block */ void f() {}',
        'var x = 0xFF; // hex',
      ]) {
        final result = dartHighlighter().parse(
          source: source,
          language: Languages.dart,
        );
        expect(result.toTextSpan().toPlainText(), source);
      }
    });

    test('parsing twice on one instance is stable', () {
      final highlight = dartHighlighter();
      final first = highlight
          .parse(source: dartSample, language: Languages.dart)
          .toHtml();
      final second = highlight
          .parse(source: dartSample, language: Languages.dart)
          .toHtml();
      expect(second, first);
    });

    test('instances do not share registrations', () {
      final withDart = dartHighlighter();
      final empty = Highlight();

      expect(
        withDart
            .parse(source: 'void main() {}', language: Languages.dart)
            .toHtml(),
        contains('hljs-keyword'),
      );
      expect(
        empty
            .parse(source: 'void main() {}', language: Languages.dart)
            .toHtml(),
        'void main() {}',
      );
    });
  });

  group('Result HTML and CSS', () {
    test('toHtml adds the hljs- prefix unless noPrefix is set', () {
      final result = Result(
        nodes: [
          Node(className: 'keyword', value: 'void'),
          Node(value: ' '),
          Node(className: 'string', value: 'x', noPrefix: true),
        ],
      );
      expect(
        result.toHtml(),
        '<span class="hljs-keyword">void</span> '
        '<span class="string">x</span>',
      );
    });

    test('toHtml skips spans without content', () {
      final result = Result(
        nodes: [
          Node(className: 'comment', children: []),
          Node(value: 'text'),
        ],
      );
      expect(result.toHtml(), 'text');
    });

    test('toHtml tolerates empty nodes', () {
      expect(Result().toHtml(), isEmpty);
    });

    test('getSelectionCss uses the given colors', () {
      final css = Result().getSelectionCss(
        selectionColor: '#ff0',
        selectionTextColor: '#000',
      );
      expect(css, contains('::selection'));
      expect(css, contains('::-moz-selection'));
      expect(css, contains('background-color: #ff0;'));
      expect(css, contains('color: #000;'));
    });

    test('toHtmlWithStyles wraps the HTML in a style block', () {
      final result = dartHighlighter().parse(
        source: 'void main() {}',
        language: Languages.dart,
      );
      final html = result.toHtmlWithStyles();
      expect(html, contains('<style>'));
      expect(html, contains('::selection'));
      expect(html, contains(result.toHtml()));
    });
  });

  group('TextSpan output', () {
    test('round-trips the source text', () {
      final result = dartHighlighter().parse(
        source: dartSample,
        language: Languages.dart,
      );
      expect(result.toTextSpan().toPlainText(), dartSample);
    });

    test('applies the default keyword and comment styles', () {
      final result = dartHighlighter().parse(
        source: dartSample,
        language: Languages.dart,
      );
      final span = result.toTextSpan();

      expect(styleOf(span, 'void')?.color, const Color(0xFF569cd6));
      expect(styleOf(span, '// greet')?.color, const Color(0xFF6a9955));
      expect(styleOf(span, '// greet')?.fontStyle, FontStyle.italic);
      expect(styleOf(span, 'int')?.color, const Color(0xFF4ec9b0));
    });

    test('uses baseStyle as the default text style', () {
      final result = dartHighlighter().parse(
        source: 'final x = 1;',
        language: Languages.dart,
      );
      const base = TextStyle(fontSize: 20, color: Color(0xFF000000));
      final span = result.toTextSpan(baseStyle: base);

      for (final leaf in flattenSpans(span)) {
        expect(leaf.style?.fontSize, 20);
      }
      expect(styleOf(span, 'final')?.color, const Color(0xFF569cd6));
    });

    test('custom styles override defaults', () {
      final result = dartHighlighter().parse(
        source: 'void main() {}',
        language: Languages.dart,
      );
      const custom = TextStyle(
        color: Color(0xFFff0000),
        fontStyle: FontStyle.italic,
      );
      final span = result.toTextSpan(customStyles: {'keyword': custom});

      expect(styleOf(span, 'void')?.color, const Color(0xFFff0000));
      expect(styleOf(span, 'void')?.fontStyle, FontStyle.italic);
    });

    test('handles empty nodes', () {
      expect(Result().toTextSpan().toPlainText(), isEmpty);
    });
  });

  group('Auto detection', () {
    test('picks the most relevant language', () {
      final highlight = Highlight()
        ..registerLanguage(Languages.dart, dart)
        ..registerLanguage(Languages.python, python)
        ..registerLanguage(Languages.javascript, javascript);

      final result = highlight.parse(
        source: 'def foo(x):\n    return x + 1\n',
        autoDetection: true,
      );

      expect(result.language, Languages.python);
      expect(result.toHtml(), contains('hljs-keyword'));
    });

    test('skips plaintext instead of aborting the search', () {
      // Regression: a registered language with disableAutodetect used to stop
      // auto-detection entirely, returning unhighlighted source.
      final highlight = Highlight()
        ..registerLanguage(Languages.plaintext, plaintext)
        ..registerLanguage(Languages.python, python);

      final result = highlight.parse(
        source: 'def foo(x):\n    return x + 1\n',
        autoDetection: true,
      );

      expect(result.language, Languages.python);
      expect(result.relevance, greaterThan(0));
      expect(
        result.toHtml(),
        contains('<span class="hljs-keyword">def</span>'),
      );
    });

    test('Languages.all triggers auto detection', () {
      final highlight = Highlight()
        ..registerLanguage(Languages.plaintext, plaintext)
        ..registerLanguage(Languages.dart, dart)
        ..registerLanguage(Languages.python, python);

      final result = highlight.parse(
        source: 'void main() { print(1); }',
        language: Languages.all,
      );

      expect(result.language, Languages.dart);
    });

    test('records a second best candidate', () {
      final highlight = Highlight()
        ..registerLanguage(Languages.dart, dart)
        ..registerLanguage(Languages.python, python)
        ..registerLanguage(Languages.javascript, javascript);

      final result = highlight.parse(
        source: 'def foo(x):\n    return x + 1\n',
        autoDetection: true,
      );

      expect(result.language, Languages.python);
      expect(result.secondBest?.language, isNot(Languages.python));
    });

    test('returns plaintext when nothing is registered', () {
      final result = Highlight().parse(
        source: 'void main() {}',
        autoDetection: true,
      );
      expect(result.language, isNull);
      expect(result.toHtml(), 'void main() {}');
    });

    test('registerAllLanguages enables detection across the catalogue', () {
      final highlight = Highlight()..registerAllLanguages();
      final result = highlight.parse(
        source: 'def foo(x):\n    return x + 1\n',
        autoDetection: true,
      );
      expect(result.language, Languages.python);
      expect(result.toHtml(), contains('hljs-keyword'));
    });
  });

  group('Sub-languages', () {
    test('dart doc comments are highlighted as markdown', () {
      final highlight = Highlight()
        ..registerLanguage(Languages.dart, dart)
        ..registerLanguage(Languages.markdown, markdown);

      final result = highlight.parse(
        source: '/** Hello **world** and `code` */\nvoid main() {}',
        language: Languages.dart,
      );
      final html = result.toHtml();

      expect(html, contains('class="language-markdown"'));
      expect(html, contains('hljs-strong'));
      expect(html, isNot(contains('Languages.markdown')));
      expect(
        result.toTextSpan().toPlainText(),
        '/** Hello **world** and `code` */\nvoid main() {}',
      );
    });

    test('xml script tags use the javascript grammar', () {
      final highlight = Highlight()
        ..registerLanguage(Languages.xml, xml)
        ..registerLanguage(Languages.javascript, javascript);

      final result = highlight.parse(
        source: '<div><script>var x = 1;</script></div>',
        language: Languages.xml,
      );
      final html = result.toHtml();

      expect(html, contains('class="language-javascript"'));
      expect(html, contains('<span class="hljs-keyword">var</span>'));
      expect(html, contains('<span class="hljs-number">1</span>'));
    });

    test('missing sub-language grammars degrade to plain text', () {
      final highlight = Highlight()
        ..registerLanguage(Languages.xml, xml)
        ..registerLanguage(Languages.dart, dart);

      final result = highlight.parse(
        source: '<div><script>var x = 1;</script></div>',
        language: Languages.xml,
      );
      final html = result.toHtml();

      expect(html, contains('var x = 1;'));
      expect(html, isNot(contains('language-')));
      expect(
        result.toTextSpan().toPlainText(),
        '<div><script>var x = 1;</script></div>',
      );
    });

    test('unregistered single sub-language falls back to plain text', () {
      final highlight = Highlight()
        ..registerLanguage(Languages.dockerfile, dockerfile);
      final result = highlight.parse(
        source: 'FROM ubuntu:20.04\nRUN echo "hi"\n',
        language: Languages.dockerfile,
      );
      expect(result.toHtml(), contains('echo'));
      expect(
        result.toTextSpan().toPlainText(),
        'FROM ubuntu:20.04\nRUN echo "hi"\n',
      );
    });

    test('dockerfile RUN uses the bash grammar when registered', () {
      final highlight = Highlight()
        ..registerLanguage(Languages.dockerfile, dockerfile)
        ..registerLanguage(Languages.bash, bash);

      final result = highlight.parse(
        source: 'FROM ubuntu:20.04\nRUN echo "hi"\n',
        language: Languages.dockerfile,
      );
      final html = result.toHtml();

      expect(html, contains('class="language-bash"'));
      expect(html, contains('<span class="hljs-built_in">echo</span>'));
    });
  });

  group('Keyword handling', () {
    test('respects keyword relevance weights', () {
      final custom = Mode(keywords: 'alpha|5 beta', contains: []);
      final result = Highlight()
          .registerWith(Languages.plaintext, custom)
          .parse(source: 'alpha beta', language: Languages.plaintext);

      expect(result.relevance, 6); // 5 + 1 keyword weights
      expect(
        result.toHtml(),
        '<span class="hljs-keyword">alpha</span> <span class="hljs-keyword">beta</span>',
      );
    });

    test('tolerates grammars containing a literal pipe keyword', () {
      // Regression: `hy` declares `|` and `|=` as keywords, which used to throw
      // a FormatException while compiling keyword weights.
      final highlight = Highlight()
        ..registerLanguage(Languages.hy, hy)
        ..registerLanguage(Languages.python, python);
      expect(
        () => highlight.parse(
          source: '(defn f [x] (| x 1))',
          language: Languages.hy,
        ),
        returnsNormally,
      );
    });

    test('keyword weights of zero do not inflate relevance', () {
      final custom = Mode(keywords: 'noise|0 signal', contains: []);
      final result = Highlight()
          .registerWith(Languages.plaintext, custom)
          .parse(source: 'noise', language: Languages.plaintext);
      expect(result.relevance, 0);
    });
  });

  group('Language samples', () {
    final cases = <String, (Languages, Mode, String, List<String>)>{
      'python': (
        Languages.python,
        python,
        'def foo(x):\n    # hi\n    return "s" + str(1)\n',
        ['function', 'keyword', 'comment', 'string'],
      ),
      'javascript': (
        Languages.javascript,
        javascript,
        'const f = (x) => `hi \${x}`; // c\nclass A {}\n',
        ['keyword', 'string', 'subst', 'comment'],
      ),
      'json': (
        Languages.json,
        json,
        '{"a": 1, "b": [true, null]}',
        ['attr', 'number', 'literal'],
      ),
      'xml': (
        Languages.xml,
        xml,
        '<div class="a">hi &amp;</div>',
        ['tag', 'name', 'attr', 'string', 'symbol'],
      ),
      'css': (
        Languages.css,
        css,
        'body { color: #fff; margin: 10px; }',
        ['selector-tag', 'attribute', 'number'],
      ),
      'bash': (
        Languages.bash,
        bash,
        '#!/bin/bash\necho "hi" # c\n',
        ['meta', 'built_in', 'string', 'comment'],
      ),
      'yaml': (
        Languages.yaml,
        yaml,
        'a: 1\nb: "x"\n# c\n',
        ['attr', 'number', 'string', 'comment'],
      ),
      'sql': (
        Languages.sql,
        sql,
        'SELECT * FROM users WHERE id = 1; -- c\n',
        ['keyword', 'number', 'comment'],
      ),
      'cpp': (
        Languages.cpp,
        cpp,
        '#include <iostream>\nint main() { return 0; }\n',
        ['meta', 'meta-keyword', 'function', 'keyword'],
      ),
      'java': (
        Languages.java,
        java,
        'public class A { public static void main(String[] a) {} }\n',
        ['keyword', 'class', 'title', 'function'],
      ),
      'php': (
        Languages.php,
        php,
        '<?php echo "hi"; ?>\n',
        ['meta', 'keyword', 'string'],
      ),
      'ruby': (
        Languages.ruby,
        ruby,
        'def foo(x)\n  puts "hi #{x}"\nend\n',
        ['function', 'keyword', 'string', 'subst'],
      ),
      'rust': (
        Languages.rust,
        rust,
        'fn main() { let x: i32 = 1; }\n',
        ['function', 'keyword', 'number'],
      ),
      'go': (
        Languages.go,
        go,
        'package main\nfunc main() { fmt.Println("hi") }\n',
        ['keyword', 'function', 'title', 'string'],
      ),
      'swift': (
        Languages.swift,
        swift,
        'let x = "hi"\nfunc f(a: Int) -> Int { return a }\n',
        ['keyword', 'string', 'function', 'type'],
      ),
      'kotlin': (
        Languages.kotlin,
        kotlin,
        'fun main() { val x = 1; println("hi") }\n',
        ['function', 'keyword', 'number', 'string'],
      ),
      'typescript': (
        Languages.typescript,
        typescript,
        'const x: number = 1;\ninterface A { b: string; }\n',
        ['keyword', 'built_in', 'number'],
      ),
      'markdown': (
        Languages.markdown,
        markdown,
        '# Title\n\n**bold** and `code`\n',
        ['section', 'strong', 'code'],
      ),
      'ini': (
        Languages.ini,
        ini,
        '[section]\nkey = "value"\n; comment\n',
        ['section', 'attr', 'string', 'comment'],
      ),
      'diff': (
        Languages.diff,
        diff,
        '--- a\n+++ b\n@@ -1 +1 @@\n-old\n+new\n',
        ['comment', 'deletion', 'addition'],
      ),
      'lua': (
        Languages.lua,
        lua,
        'local function f(x) return x + 1 end\n',
        ['keyword', 'function', 'number'],
      ),
      'scala': (
        Languages.scala,
        scala,
        'object A { def main(args: Array[String]) = println("hi") }\n',
        ['class', 'keyword', 'function', 'string'],
      ),
      'powershell': (
        Languages.powershell,
        powershell,
        'Get-ChildItem -Path .\n',
        ['built_in', 'literal'],
      ),
      'http': (
        Languages.http,
        http,
        'GET /index.html HTTP/1.1\nHost: example.com\n\n',
        ['keyword', 'string', 'attribute'],
      ),
      'dockerfile': (
        Languages.dockerfile,
        dockerfile,
        'FROM ubuntu:20.04\nRUN echo "hi"\n',
        ['keyword', 'number'],
      ),
    };

    for (final entry in cases.entries) {
      test('${entry.key} produces expected token classes', () {
        final (language, mode, source, expectedClasses) = entry.value;
        final highlight = Highlight()
          ..registerLanguage(language, mode)
          ..registerAllLanguages();

        final result = highlight.parse(source: source, language: language);
        final html = result.toHtml();

        for (final className in expectedClasses) {
          expect(
            html,
            contains('hljs-$className'),
            reason: '${entry.key} should emit $className',
          );
        }
        expect(result.toTextSpan().toPlainText(), source);
      });
    }
  });

  group('All registered languages', () {
    test('registerAllLanguages covers the catalogue', () {
      final highlight = Highlight()..registerAllLanguages();
      final result = highlight.parse(
        source: 'x = 1',
        language: Languages.plaintext,
      );
      expect(result, isNotNull);
      expect(allLanguages.length, greaterThan(180));
    });

    test('every language parses a generic snippet without throwing', () {
      final highlight = Highlight()..registerAllLanguages();
      final source = 'var x = 1; // hi\nfunction f(a) { return "s" + a; }\n';

      final failures = <String>[];
      for (final entry in allLanguages.entries) {
        final normalized = entry.key.replaceAll('-', '').toLowerCase();
        final language = Languages.values.firstWhere(
          (l) => l.name.toLowerCase() == normalized,
          orElse: () => Languages.plaintext,
        );
        try {
          final result = highlight.parse(source: source, language: language);
          final text = result.toTextSpan().toPlainText();
          if (text != source) {
            failures.add('${entry.key}: text changed');
          }
          result.toHtml();
        } catch (error) {
          failures.add('${entry.key}: $error');
        }
      }

      expect(failures, isEmpty);
    });
  });
}

extension on Highlight {
  /// Small helper so tests can register a language inline.
  Highlight registerWith(Languages language, Mode mode) {
    registerLanguage(language, mode);
    return this;
  }
}
