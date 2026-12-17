
## 0.0.8

### Fixed
* Auto-detection no longer stops at the first non-detectable language
  (e.g. `plaintext`); unregistered candidates are skipped instead of aborting
  the whole search. This also fixes sub-language highlighting (`<script>`,
  `<style>`, `RUN`, doc comments) when only some grammars are registered.
* Sub-language spans now use `language-<name>` CSS classes instead of
  `Languages.<name>`.
* Keyword compilation tolerates grammars that contain a literal `|` keyword
  (e.g. `hy`), instead of throwing a `FormatException`.
* Modes whose `begin` pattern uses look-ahead (e.g. `ini` keys, XML
  `<script>`/`<style>` tags) are now detected correctly.
* Sub-language continuations are stored between chunks.
* Illegal lexeme fallback keeps the requested language on the result.

### Added
* `Highlight.registerAllLanguages()` to register the whole catalogue at once.
* `Languages.all` can be passed to `Highlight.parse` to trigger auto-detection.
* `Mode` and `Result` are exported from the main library, together with the
  Flutter text types used by `Result.toTextSpan()`.
* `test/base_cod_view_test.dart` with 60 tests covering parsing, HTML/TextSpan
  output, auto-detection, sub-languages and every bundled grammar.

### Changed
* `Highlight.parse` no longer requires `language`; it is optional when
  `autoDetection` is enabled.
* `Result.toHtml`/`toTextSpan` are null-safe, default text styles are constant,
  and the deprecated `flutter/material.dart` import was replaced with
  `flutter/painting.dart`.
* Removed the unused internal `substring` helper and dead alias lookup code.
* Example app and example test updated to match the current demo.

## 0.0.7

* Add dartdoc documentation to public API (20%+ documented)
* Improve package pub points

## 0.0.6

* Fix pub point


## 0.0.5

* Fix pub point


## 0.0.4 - 2025-11-18

### Fixed
* Fixed syntax highlighting color inheritance in 
* Corrected style propagation to child nodes
* Resolved issue where all text appeared white/gray


## 0.0.3

* Fixed property naming across language definitions
* Fix pub point


## 0.0.2

* Added text selection color support with `::selection` CSS
* Added `getSelectionCss()` method to get selection styles
* Added `toHtmlWithStyles()` method for complete HTML with inline CSS
* Improved code highlighting with customizable selection colors
* Added comprehensive example with WebView integration
* Support for multiple languages (Dart, JavaScript, Python)

## 0.0.1

* Initial release
* Basic syntax highlighting support
* HTML output generation
