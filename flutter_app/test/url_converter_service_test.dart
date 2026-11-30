import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:review_link_generator/data/services/input_content_classifier.dart';
import 'package:review_link_generator/data/services/ndef_size_calculator.dart';
import 'package:review_link_generator/data/services/places_autocomplete_service.dart';
import 'package:review_link_generator/data/services/url_converter_service.dart';

void main() {
  group('UrlConverterService - Place ID & Hex Extraction', () {
    test('converts canonical Googleplex feature hex ID to exact ChIJ Place ID', () {
      const hexFeature = '0x808fba02425dad8f:0x6c296c66619367e0';
      final placeId = UrlConverterService.hexToPlaceId(hexFeature);
      expect(placeId, equals('ChIJj61dQgK6j4AR4GeTYWZsKWw'));
    });

    test('extracts Place ID from direct placeid query, ChIJ token, and !1s hex', () {
      expect(
        UrlConverterService.parsePlaceIdFromText(
          'https://search.google.com/local/writereview?placeid=ChIJN1t_tDeuEmsRUsoyG83frY4',
        ),
        equals('ChIJN1t_tDeuEmsRUsoyG83frY4'),
      );

      expect(
        UrlConverterService.parsePlaceIdFromText(
          'https://www.google.com/maps/place/Googleplex/@37.422,-122.084,17z/data=!3m1!4b1!4m6!3m5!1s0x808fba02425dad8f:0x6c296c66619367e0!8m2',
        ),
        equals('ChIJj61dQgK6j4AR4GeTYWZsKWw'),
      );

      expect(
        UrlConverterService.parsePlaceIdFromText(
          'https://www.google.com/maps?ftid=0x808fba02425dad8f%3A0x6c296c66619367e0',
        ),
        equals('ChIJj61dQgK6j4AR4GeTYWZsKWw'),
      );
    });
  });

  group('UrlConverterService - analyzeAndConvert', () {
    test('converts full Google Maps URL into both 5-Star Review and Location URLs', () async {
      final service = UrlConverterService();
      const mapsUrl =
          'https://www.google.com/maps/place/Googleplex/data=!4m2!3m1!1s0x808fba02425dad8f:0x6c296c66619367e0';

      final result = await service.analyzeAndConvert(
        mapsUrl,
        isOnline: true,
        explicitConvertAction: true,
      );

      expect(result.errorType, isNull);
      expect(result.isConvertedMapsPlace, isTrue);
      expect(result.placeId, equals('ChIJj61dQgK6j4AR4GeTYWZsKWw'));
      expect(
        result.reviewUrl,
        equals(
          'https://search.google.com/local/writereview?placeid=ChIJj61dQgK6j4AR4GeTYWZsKWw',
        ),
      );
      expect(result.locationUrl, equals(mapsUrl));
    });

    test('resolves maps.app.goo.gl shortlink via HTTP client', () async {
      final mockClient = MockClient((http.Request request) async {
        if (request.url.host == 'unshorten.me') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'resolved_url':
                  'https://www.google.com/maps/place/?q=place_id:ChIJN1t_tDeuEmsRUsoyG83frY4',
            }),
            200,
          );
        }
        return http.Response('', 404);
      });

      final service = UrlConverterService(httpClient: mockClient);
      final result = await service.analyzeAndConvert(
        'https://maps.app.goo.gl/xyz987',
        isOnline: true,
        explicitConvertAction: true,
      );

      expect(result.errorType, isNull);
      expect(result.placeId, equals('ChIJN1t_tDeuEmsRUsoyG83frY4'));
      expect(
        result.reviewUrl,
        equals(
          'https://search.google.com/local/writereview?placeid=ChIJN1t_tDeuEmsRUsoyG83frY4',
        ),
      );
      expect(result.locationUrl, equals('https://maps.app.goo.gl/xyz987'));
    });

    test('returns noInternet when resolving shortlink while offline', () async {
      final service = UrlConverterService();
      final result = await service.analyzeAndConvert(
        'https://maps.app.goo.gl/offline123',
        isOnline: false,
        explicitConvertAction: true,
      );

      expect(result.reviewUrl, isNull);
      expect(result.errorType, equals(DirectUrlError.noInternet));
    });

    test('normalizes custom external website URLs without Maps switcher', () async {
      final service = UrlConverterService();
      final result = await service.analyzeAndConvert(
        'menu.myrestaurant.com/order',
        isOnline: true,
        explicitConvertAction: true,
      );

      expect(result.errorType, isNull);
      expect(result.placeId, isNull);
      expect(result.locationUrl, isNull);
      expect(result.contentKind, equals(InputContentKind.url));
      expect(result.reviewUrl, equals('https://menu.myrestaurant.com/order'));
    });

    test('accepts plain text and mixed text+link as text payloads without Maps conversion', () async {
      final service = UrlConverterService();

      final plain = await service.analyzeAndConvert(
        'مرحبا بكم في المقهى',
        isOnline: true,
        explicitConvertAction: true,
      );
      expect(plain.errorType, isNull);
      expect(plain.contentKind, equals(InputContentKind.plainText));
      expect(plain.reviewUrl, equals('مرحبا بكم في المقهى'));
      expect(plain.placeId, isNull);

      final mixedWithMaps = await service.analyzeAndConvert(
        'Visit us at https://maps.app.goo.gl/xyz987 today',
        isOnline: true,
        explicitConvertAction: true,
      );
      expect(mixedWithMaps.errorType, isNull);
      expect(mixedWithMaps.contentKind, equals(InputContentKind.mixedText));
      expect(
        mixedWithMaps.reviewUrl,
        equals('Visit us at https://maps.app.goo.gl/xyz987 today'),
      );
      expect(mixedWithMaps.placeId, isNull);
      expect(mixedWithMaps.isConvertedMapsPlace, isFalse);
    });
  });

  group('InputContentClassifier', () {
    test('classifies maps links, standalone URLs, plain text, and mixed text accurately', () {
      expect(InputContentClassifier.classify('   '), equals(InputContentKind.empty));

      expect(
        InputContentClassifier.classify('https://maps.app.goo.gl/abc123'),
        equals(InputContentKind.mapsPlace),
      );
      expect(
        InputContentClassifier.classify('ChIJN1t_tDeuEmsRUsoyG83frY4'),
        equals(InputContentKind.mapsPlace),
      );

      expect(
        InputContentClassifier.classify('https://example.com/menu'),
        equals(InputContentKind.url),
      );
      expect(
        InputContentClassifier.classify('menu.myrestaurant.com/order'),
        equals(InputContentKind.url),
      );
      expect(
        InputContentClassifier.classify('tel:+962791234567'),
        equals(InputContentKind.url),
      );
      expect(
        InputContentClassifier.classify('mailto:hello@example.com'),
        equals(InputContentKind.url),
      );

      // Numbers, versions, and dotted words must NOT be misclassified as URLs.
      expect(
        InputContentClassifier.classify('3.14'),
        equals(InputContentKind.plainText),
      );
      expect(
        InputContentClassifier.classify('v2.2.0'),
        equals(InputContentKind.plainText),
      );
      expect(
        InputContentClassifier.classify('مرحباً.'),
        equals(InputContentKind.plainText),
      );
      expect(
        InputContentClassifier.classify('Welcome to our shop\nOpen 9am - 10pm'),
        equals(InputContentKind.plainText),
      );

      // Mixed text + links (single or multiple, regular or Maps).
      expect(
        InputContentClassifier.classify('Check our menu https://cafe.com/menu'),
        equals(InputContentKind.mixedText),
      );
      expect(
        InputContentClassifier.classify('https://a.com https://b.com'),
        equals(InputContentKind.mixedText),
      );
      expect(
        InputContentClassifier.classify('Zaid Cafe https://maps.app.goo.gl/abc'),
        equals(InputContentKind.mixedText),
      );
    });
  });

  group('NdefSizeCalculator', () {
    test('computes exact NDEF message bytes for RTD_TEXT and RTD_URI records', () {
      expect(
        NdefSizeCalculator.calculateMessageBytes('', isTextRecord: true),
        equals(0),
      );
      expect(
        NdefSizeCalculator.calculateMessageBytes('', isTextRecord: false),
        equals(0),
      );

      // Text: 4 (header) + 1 (status) + 2 (lang) + 5 ('Hello') = 12
      expect(
        NdefSizeCalculator.calculateMessageBytes('Hello', isTextRecord: true),
        equals(12),
      );

      // Arabic UTF-8: 4 + 1 + 2 + 10 ('مرحبا' = 5*2 bytes) = 17
      expect(
        NdefSizeCalculator.calculateMessageBytes('مرحبا', isTextRecord: true),
        equals(17),
      );

      // Long text (>255 payload): 7 (header) + 1 + 2 + 260 = 270
      expect(
        NdefSizeCalculator.calculateMessageBytes('a' * 260, isTextRecord: true),
        equals(270),
      );

      // URL prefix compression: 'https://' compressed to 1 byte code
      expect(
        NdefSizeCalculator.calculateMessageBytes(
          'https://example.com',
          isTextRecord: false,
        ),
        equals(16),
      );
      expect(
        NdefSizeCalculator.calculateMessageBytes(
          'HTTPS://example.com',
          isTextRecord: false,
        ),
        equals(16),
      );
      expect(
        NdefSizeCalculator.calculateMessageBytes(
          'https://www.google.com/maps/place/?q=place_id:ChIJN1t_tDeuEmsRUsoyG83frY4',
          isTextRecord: false,
        ),
        equals(66),
      );
      expect(
        NdefSizeCalculator.calculateMessageBytes(
          'https://search.google.com/local/writereview?placeid=ChIJN1t_tDeuEmsRUsoyG83frY4',
          isTextRecord: false,
        ),
        equals(76),
      );
      expect(
        NdefSizeCalculator.calculateMessageBytes(
          'tel:+962791234567',
          isTextRecord: false,
        ),
        equals(18),
      );
      expect(
        NdefSizeCalculator.calculateMessageBytes(
          'mailto:hi@a.co',
          isTextRecord: false,
        ),
        equals(12),
      );
      expect(
        NdefSizeCalculator.calculateMessageBytes(
          'geo:31.95,35.91',
          isTextRecord: false,
        ),
        equals(20),
      );
    });
  });

  group('PlacesAutocompleteService', () {
    test('calls Cloudflare Worker proxy without exposed API keys, parses results, caches, and handles 429', () async {
      var callCount = 0;
      late http.Request capturedRequest;
      var statusCode = 200;

      final mockClient = MockClient((http.Request request) async {
        callCount++;
        capturedRequest = request;
        if (statusCode == 429) {
          return http.Response('{"error":"rate_limited"}', 429);
        }
        if (statusCode == 503) {
          return http.Response(
            '{"error":"monthly_quota_exceeded","quotaExhausted":true}',
            503,
          );
        }
        return http.Response(
          jsonEncode(<String, dynamic>{
            'suggestions': <Map<String, dynamic>>[
              <String, dynamic>{
                'placePrediction': <String, dynamic>{
                  'placeId': 'ChIJN1t_tDeuEmsRUsoyG83frY4',
                  'structuredFormat': <String, dynamic>{
                    'mainText': <String, dynamic>{'text': 'Google Sydney'},
                    'secondaryText': <String, dynamic>{
                      'text': 'Pyrmont NSW, Australia',
                    },
                  },
                },
              },
            ],
          }),
          200,
        );
      });

      final service = PlacesAutocompleteService(httpClient: mockClient);

      final first = await service.fetchSuggestions(
        'Google Sydney',
        languageCode: 'en',
      );
      expect(callCount, equals(1));
      expect(
        capturedRequest.url.toString(),
        equals(
          'https://quick-nfc.zaid2007work.workers.dev/v1/places/autocomplete',
        ),
      );
      expect(
        capturedRequest.headers['X-QuickNFC-Client'],
        equals('flutter-android'),
      );
      expect(capturedRequest.headers.containsKey('X-Goog-Api-Key'), isFalse);
      expect(capturedRequest.headers.containsKey('Referer'), isFalse);
      expect(capturedRequest.headers.containsKey('Origin'), isFalse);
      expect(first.rateLimited, isFalse);
      expect(first.suggestions, hasLength(1));
      expect(first.suggestions.first.placeId, equals('ChIJN1t_tDeuEmsRUsoyG83frY4'));
      expect(first.suggestions.first.mainText, equals('Google Sydney'));
      expect(
        first.suggestions.first.secondaryText,
        equals('Pyrmont NSW, Australia'),
      );

      // Cached repeat query must not hit network again.
      final cached = await service.fetchSuggestions(
        'Google Sydney',
        languageCode: 'en',
      );
      expect(callCount, equals(1));
      expect(cached.suggestions, hasLength(1));

      // HTTP 429 propagates rateLimited: true.
      statusCode = 429;
      final limited = await service.fetchSuggestions(
        'Another Place',
        languageCode: 'ar',
      );
      expect(callCount, equals(2));
      expect(limited.rateLimited, isTrue);
      expect(limited.quotaExhausted, isFalse);

      // HTTP 503 propagates quotaExhausted: true.
      statusCode = 503;
      final exhausted = await service.fetchSuggestions(
        'Third Place',
        languageCode: 'en',
      );
      expect(callCount, equals(3));
      expect(exhausted.quotaExhausted, isTrue);
    });

    test('checks monthly quota status endpoint accurately', () async {
      var exhaustedFlag = true;
      final mockClient = MockClient((http.Request request) async {
        expect(
          request.url.toString(),
          equals('https://quick-nfc.zaid2007work.workers.dev/v1/places/status'),
        );
        return http.Response(
          jsonEncode(<String, dynamic>{
            'available': !exhaustedFlag,
            'quotaExhausted': exhaustedFlag,
          }),
          200,
        );
      });

      final service = PlacesAutocompleteService(httpClient: mockClient);
      expect(await service.isMonthlyQuotaExhausted(), isTrue);

      exhaustedFlag = false;
      expect(await service.isMonthlyQuotaExhausted(), isFalse);
    });
  });
}
