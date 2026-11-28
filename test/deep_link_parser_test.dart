import 'package:flutter_test/flutter_test.dart';
import 'package:pomelo/pages/qr_scanner_page.dart';

void main() {
  group('extractSubscriptionUrl', () {
    test('accepts direct http and https links', () {
      expect(
        extractSubscriptionUrl('https://sub.example.com/clash.yaml'),
        'https://sub.example.com/clash.yaml',
      );
    });

    test('decodes clash:// and mihomo:// deep links', () {
      const deepLink =
          'clash://install-config?url=https%3A%2F%2Fsub.example.com%2Fapi%3Ftoken%3Dabc&name=VIP';
      expect(
        extractSubscriptionUrl(deepLink),
        'https://sub.example.com/api?token=abc',
      );

      const mihomoLink =
          'mihomo://install-config?url=https%3A%2F%2Fexample.org%2Fsub';
      expect(
        extractSubscriptionUrl(mihomoLink),
        'https://example.org/sub',
      );
    });

    test('rejects invalid text', () {
      expect(extractSubscriptionUrl('not a url'), isNull);
      expect(extractSubscriptionUrl(''), isNull);
    });
  });
}
