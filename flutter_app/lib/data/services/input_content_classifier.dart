import 'url_converter_service.dart';

/// Semantic classification of user input in the unified Direct tab.
enum InputContentKind {
  empty,
  mapsPlace,
  url,
  mixedText,
  plainText;

  /// Whether this content must be written as an NDEF `RTD_TEXT` record.
  bool get isTextRecord =>
      this == InputContentKind.plainText || this == InputContentKind.mixedText;

  /// Whether this content is a single navigable URL (`RTD_URI` / Maps link).
  bool get isLinkRecord =>
      this == InputContentKind.mapsPlace || this == InputContentKind.url;

  /// Whether "Open Link" and "Share Link" actions are meaningful & safe.
  bool get supportsOpenAndShare => isLinkRecord;
}

/// Pure, stateless classifier distinguishing Google Maps links/Place IDs,
/// standalone URLs, mixed prose+link payloads, and plain text.
abstract final class InputContentClassifier {
  static final RegExp _whitespaceRegex = RegExp(r'\s');

  static final RegExp _schemeUriRegex = RegExp(
    r'^(?:https?:\/\/\S+|tel:[+\d().\-*#]+|mailto:\S+@\S+\.\S+|sms:[+\d().\-]+|geo:[-+]?\d+(?:\.\d+)?,[-+]?\d+(?:\.\d+)?)$',
    caseSensitive: false,
  );

  static final RegExp _bareDomainRegex = RegExp(
    r'^(?:www\.)?[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)*\.[a-zA-Z]{2,}(?:[/:?#]\S*)?$',
  );

  static final RegExp _embeddedHttpRegex = RegExp(
    r'https?:\/\/\S+',
    caseSensitive: false,
  );

  static final RegExp _embeddedWwwRegex = RegExp(
    r'www\.[a-zA-Z0-9-]+\.[a-zA-Z]{2,}\S*',
    caseSensitive: false,
  );

  static final RegExp _embeddedDomainRegex = RegExp(
    r'(?:^|\s)(?:[a-zA-Z0-9-]+\.)+[a-zA-Z]{2,}(?:[/:?#]\S*)?(?=\s|$|[.,!?;:)])',
  );

  static final RegExp _hasSupportedSchemePrefix = RegExp(
    r'^(?:https?:\/\/|tel:|mailto:|sms:|geo:)',
    caseSensitive: false,
  );

  /// Classifies [rawInput] deterministically without side effects.
  static InputContentKind classify(String rawInput) {
    final text = rawInput.trim();
    if (text.isEmpty) {
      return InputContentKind.empty;
    }

    // Any whitespace (multi-word prose, text + link, multiple links, or text +
    // Maps link) is always treated as an NDEF Text payload.
    if (_whitespaceRegex.hasMatch(text)) {
      return containsEmbeddedLink(text)
          ? InputContentKind.mixedText
          : InputContentKind.plainText;
    }

    // Single-token: Google Maps / Place ID / review link takes highest priority.
    if (RegExp(r'writereview\?placeid=', caseSensitive: false).hasMatch(text) ||
        UrlConverterService.isGoogleMapsUrl(text) ||
        UrlConverterService.parsePlaceIdFromText(text) != null) {
      return InputContentKind.mapsPlace;
    }

    if (_schemeUriRegex.hasMatch(text) || _bareDomainRegex.hasMatch(text)) {
      return InputContentKind.url;
    }

    return InputContentKind.plainText;
  }

  /// Returns `true` when multi-word [text] contains at least one embedded URL
  /// or domain token.
  static bool containsEmbeddedLink(String text) {
    return _embeddedHttpRegex.hasMatch(text) ||
        _embeddedWwwRegex.hasMatch(text) ||
        _embeddedDomainRegex.hasMatch(text);
  }

  /// Preserves supported URI schemes (`http://`, `https://`, `tel:`, `mailto:`,
  /// `sms:`, `geo:`) and prepends `https://` to bare domains.
  static String normalizeUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (_hasSupportedSchemePrefix.hasMatch(trimmed)) {
      return trimmed;
    }
    return 'https://$trimmed';
  }
}
