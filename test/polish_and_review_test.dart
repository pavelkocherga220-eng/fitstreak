import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/config/legal_config.dart';
import 'package:fitstreak/services/review_service.dart';

void main() {
  group('ReviewService', () {
    test('запрашивает оценку только начиная с 3-й тренировки и ровно один раз', () {
      expect(
        ReviewService.shouldRequestReview(
          totalWorkouts: 2,
          alreadyRequested: false,
        ),
        isFalse,
      );
      expect(
        ReviewService.shouldRequestReview(
          totalWorkouts: 3,
          alreadyRequested: false,
        ),
        isTrue,
      );
      expect(
        ReviewService.shouldRequestReview(
          totalWorkouts: 10,
          alreadyRequested: true,
        ),
        isFalse,
      );
    });
  });

  group('LegalConfig.bugReportUri', () {
    test('формирует корректную mailto-ссылку с версией приложения', () {
      final uri = LegalConfig.bugReportUri;
      expect(uri.scheme, 'mailto');
      expect(uri.path, LegalConfig.supportEmail);
      expect(uri.queryParameters['subject'], contains(LegalConfig.appVersion));
    });
  });
}
