import 'package:flutter_test/flutter_test.dart';
import 'package:pomelo/core/models/profile_models.dart';

void main() {
  group('SubscriptionUserInfo.parseHeader', () {
    test('parses standard Clash subscription-userinfo header', () {
      const header =
          'upload=1073741824; download=2147483648; total=10737418240; expire=1798761600';
      final info = SubscriptionUserInfo.parseHeader(header);

      expect(info, isNotNull);
      expect(info!.uploadBytes, 1073741824);
      expect(info.downloadBytes, 2147483648);
      expect(info.usedBytes, 3221225472);
      expect(info.totalBytes, 10737418240);
      expect(info.usedRatio, closeTo(0.3, 0.001));
      expect(info.expireAt, isNotNull);
    });

    test('handles missing expire and empty headers gracefully', () {
      expect(SubscriptionUserInfo.parseHeader(null), isNull);
      expect(SubscriptionUserInfo.parseHeader('invalid'), isNull);

      final noExpire = SubscriptionUserInfo.parseHeader(
        'upload=0; download=500; total=1000',
      );
      expect(noExpire, isNotNull);
      expect(noExpire!.expireAt, isNull);
      expect(noExpire.usedRatio, closeTo(0.5, 0.001));
    });
  });
}
