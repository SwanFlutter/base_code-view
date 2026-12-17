import 'package:flutter/painting.dart';

import '../../languages/language/languages.dart';
import 'mode.dart';
import 'node.dart';

/// Represents the result of syntax highlighting.
///
/// Contains the highlighted node tree, language information, and relevance scores.
/// Can be converted to HTML or Flutter [TextSpan] for display.
class Result {
  /// Relevance score indicating how well the syntax highlighting matched.
  /// Higher scores indicate better language detection accuracy.
  int? relevance;

  /// The root nodes containing the highlighted and styled code.
  /// These nodes can be traversed and converted to HTML or other formats.
  List<Node>? nodes;

  /// The detected or specified programming language.
  Languages? language;

  /// The top-level mode/syntax rule currently active.
  Mode? top;

  /// Second-best matching language (when using auto-detection).
  /// This is set when multiple languages could potentially match the code.
  Result? secondBest;

  Result({
    this.relevance,
    this.nodes,
    this.language,
    this.top,
    this.secondBest,
  });

  /// Returns CSS styles for code highlighting including selection color.
  ///
  /// This generates CSS rules for styling text selection in highlighted code.
  /// Supports both standard and Mozilla-specific selection pseudo-elements.
  ///
  /// Parameters:
  ///   - [selectionColor]: The background color of selected text (default: 'rgba(100, 150, 200, 0.3)')
  ///   - [selectionTextColor]: The color of selected text (default: 'inherit')
  ///
  /// Returns: CSS string with selection styles
  String getSelectionCss({
    String selectionColor = 'rgba(100, 150, 200, 0.3)',
    String selectionTextColor = 'inherit',
  }) {
    return '''
::selection {
  background-color: $selectionColor;
  color: $selectionTextColor;
}

::-moz-selection {
  background-color: $selectionColor;
  color: $selectionTextColor;
}
''';
  }

  String _escape(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }

  /// Converts the highlighted code to HTML format.
  ///
  /// Traverses the node tree and generates HTML span elements with CSS classes
  /// for syntax highlighting. The 'hljs-' prefix is added to class names unless
  /// the node has [Node.noPrefix] set to true.
  ///
  /// Returns: HTML string representation of the highlighted code
  String toHtml() {
    final buffer = StringBuffer();

    void traverse(Node node) {
      final hasContent =
          (node.value != null && node.value!.isNotEmpty) ||
          (node.children != null && node.children!.isNotEmpty);
      final shouldAddSpan = node.className != null && hasContent;

      if (shouldAddSpan) {
        final prefix = node.noPrefix ? '' : 'hljs-';
        buffer.write('<span class="$prefix${node.className}">');
      }

      if (node.value != null) {
        buffer.write(_escape(node.value!));
      } else if (node.children != null) {
        node.children!.forEach(traverse);
      }

      if (shouldAddSpan) {
        buffer.write('</span>');
      }
    }

    (nodes ?? const <Node>[]).forEach(traverse);
    return buffer.toString();
  }

  /// Converts the highlighted code to HTML with inline CSS styling.
  ///
  /// Includes both the syntax-highlighted code and CSS rules for text selection.
  /// Useful for generating complete, standalone HTML documents or snippets.
  ///
  /// Parameters:
  ///   - [selectionColor]: Background color for selected text
  ///   - [selectionTextColor]: Text color for selected text
  ///
  /// Returns: HTML string with embedded CSS styles
  String toHtmlWithStyles({
    String selectionColor = 'rgba(100, 150, 200, 0.3)',
    String selectionTextColor = 'inherit',
  }) {
    return '''
<style>
${getSelectionCss(selectionColor: selectionColor, selectionTextColor: selectionTextColor)}
</style>
${toHtml()}
''';
  }

  static const _defaultBaseStyle = TextStyle(
    fontFamily: 'monospace',
    fontSize: 14,
    color: Color(0xFFd4d4d4),
  );

  static const _defaultStyles = <String, TextStyle>{
    'keyword': TextStyle(color: Color(0xFF569cd6)),
    'string': TextStyle(color: Color(0xFFce9178)),
    'number': TextStyle(color: Color(0xFFb5cea8)),
    'comment': TextStyle(color: Color(0xFF6a9955), fontStyle: FontStyle.italic),
    'function': TextStyle(color: Color(0xFFdcdcaa)),
    'class': TextStyle(color: Color(0xFF4ec9b0)),
    'title': TextStyle(color: Color(0xFFdcdcaa)),
    'params': TextStyle(color: Color(0xFF9cdcfe)),
    'built_in': TextStyle(color: Color(0xFF4ec9b0)),
    'built-in': TextStyle(color: Color(0xFF4ec9b0)),
    'literal': TextStyle(color: Color(0xFF569cd6)),
    'type': TextStyle(color: Color(0xFF4ec9b0)),
    'attr': TextStyle(color: Color(0xFF9cdcfe)),
    'variable': TextStyle(color: Color(0xFF9cdcfe)),
    'property': TextStyle(color: Color(0xFF9cdcfe)),
    'meta': TextStyle(color: Color(0xFF569cd6)),
    'tag': TextStyle(color: Color(0xFF569cd6)),
    'name': TextStyle(color: Color(0xFF4ec9b0)),
    'builtin-name': TextStyle(color: Color(0xFF4ec9b0)),
    'selector-tag': TextStyle(color: Color(0xFF569cd6)),
    'selector-id': TextStyle(color: Color(0xFF9cdcfe)),
    'selector-class': TextStyle(color: Color(0xFFd7ba7d)),
    'selector-attr': TextStyle(color: Color(0xFF9cdcfe)),
    'selector-pseudo': TextStyle(color: Color(0xFF569cd6)),
    'addition': TextStyle(color: Color(0xFF4ec9b0)),
    'deletion': TextStyle(color: Color(0xFFf44747)),
    'regexp': TextStyle(color: Color(0xFFd16969)),
    'symbol': TextStyle(color: Color(0xFF569cd6)),
    'operator': TextStyle(color: Color(0xFFd4d4d4)),
    'punctuation': TextStyle(color: Color(0xFFd4d4d4)),
  };

  /// Converts the highlighted code to Flutter TextSpan for use with SelectableText.rich.
  ///
  /// This enables native Flutter text selection with customizable selection colors.
  /// Automatically applies predefined syntax highlighting styles from VS Code Dark theme.
  /// You can override these styles with custom [customStyles] parameter.
  ///
  /// Parameters:
  ///   - [baseStyle]: Base TextStyle applied to all text (default: monospace, gray)
  ///   - [customStyles]: Custom TextStyles mapped by CSS class name (overrides defaults)
  ///
  /// Returns: TextSpan ready for use with SelectableText.rich() or RichText widgets
  TextSpan toTextSpan({
    TextStyle? baseStyle,
    Map<String, TextStyle>? customStyles,
  }) {
    final rootStyle = baseStyle ?? _defaultBaseStyle;
    final styles = {..._defaultStyles, ...?customStyles};

    TextStyle styleFor(String? className, TextStyle inherited) {
      if (className == null) return inherited;

      // Remove 'hljs-' prefix if present.
      var name = className.replaceFirst('hljs-', '');
      var highlight = styles[name];
      if (highlight == null && name.contains('_')) {
        name = name.replaceAll('_', '-');
        highlight = styles[name];
      }
      return highlight == null ? inherited : inherited.merge(highlight);
    }

    List<InlineSpan> traverse(Node node, TextStyle inherited) {
      final style = styleFor(node.className, inherited);
      if (node.value != null) {
        return [TextSpan(text: node.value, style: style)];
      }
      if (node.children != null) {
        return [for (final child in node.children!) ...traverse(child, style)];
      }
      return const [];
    }

    return TextSpan(
      children: [
        for (final node in nodes ?? const <Node>[])
          ...traverse(node, rootStyle),
      ],
    );
  }
}
