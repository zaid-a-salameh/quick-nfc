import 'dart:convert';

/// Pure calculator for exact NFC Forum NDEF record & message byte length,
/// matching Android's `NdefRecord.createTextRecord` and `NdefRecord.createUri`.
abstract final class NdefSizeCalculator {
  /// Exact NFC Forum URI Identifier Code table matching AOSP `NdefRecord.URI_PREFIX_MAP`
  /// (codes 0x01..0x23, ordered so longer prefixes match before shorter ones).
  static const List<String> _uriPrefixMap = <String>[
    'http://www.',
    'https://www.',
    'http://',
    'https://',
    'tel:',
    'mailto:',
    'ftp://anonymous:anonymous@',
    'ftp://ftp.',
    'ftps://',
    'sftp://',
    'smb://',
    'nfs://',
    'ftp://',
    'dav://',
    'news:',
    'telnet://',
    'imap:',
    'rtsp://',
    'urn:',
    'pop:',
    'sip:',
    'sips:',
    'tftp://',
    'btspp://',
    'btl2cap://',
    'btgoep://',
    'tcpobex://',
    'irdaobex://',
    'file://',
    'urn:epc:id:',
    'urn:epc:tag:',
    'urn:epc:pat:',
    'urn:epc:raw:',
    'urn:epc:',
    'urn:nfc:',
  ];

  static final RegExp _schemeRegex = RegExp(r'^([A-Za-z][A-Za-z0-9+.-]*):');

  /// Computes total NDEF message byte size when writing [content] as a single
  /// `RTD_TEXT` (`isTextRecord: true`) or `RTD_URI` (`isTextRecord: false`) record.
  static int calculateMessageBytes(
    String content, {
    required bool isTextRecord,
  }) {
    if (content.isEmpty) return 0;

    final int payloadLength;
    if (isTextRecord) {
      // Matches MainActivity: NdefRecord.createTextRecord("ar" | "en", content)
      // Payload = status byte (1) + 2-byte ASCII language code + UTF-8 text.
      payloadLength = 1 + 2 + utf8.encode(content).length;
    } else {
      // Matches Android NdefRecord.createUri(Uri.parse(content)):
      // lowercase scheme, strip matching URI prefix code if present, prepend 1 code byte.
      final normalized = _normalizeScheme(content);
      var remainder = normalized;
      for (final prefix in _uriPrefixMap) {
        if (normalized.startsWith(prefix)) {
          remainder = normalized.substring(prefix.length);
          break;
        }
      }
      payloadLength = 1 + utf8.encode(remainder).length;
    }

    // Well-Known RTD record: flags (1) + type length (1) + payload length (1 for SR, 4 otherwise)
    // + RTD type ("T" or "U", 1 byte) + payload.
    final headerLength = payloadLength < 256 ? 4 : 7;
    return headerLength + payloadLength;
  }

  static String _normalizeScheme(String uri) {
    final match = _schemeRegex.firstMatch(uri);
    if (match == null) return uri;
    final scheme = match.group(1)!;
    return '${scheme.toLowerCase()}:${uri.substring(match.end)}';
  }
}
