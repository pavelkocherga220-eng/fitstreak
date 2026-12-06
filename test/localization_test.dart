import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:fitstreak/l10n/app_strings.dart';
import 'package:fitstreak/models/course.dart';

void main() {
  group('Локализация RU + EN', () {
    test('courses_en.json полностью совпадает по ID с courses_ru.json', () {
      final ru = CourseCatalog.fromJson(
        jsonDecode(File('assets/data/courses_ru.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      final en = CourseCatalog.fromJson(
        jsonDecode(File('assets/data/courses_en.json').readAsStringSync())
            as Map<String, dynamic>,
      );

      expect(en.exercises.keys.toSet(), ru.exercises.keys.toSet());
      expect(
        en.courses.map((c) => c.id).toList(),
        ru.courses.map((c) => c.id).toList(),
      );
      expect(en.emergencyLesson.id, ru.emergencyLesson.id);

      for (var i = 0; i < ru.courses.length; i++) {
        expect(
          en.courses[i].lessons.map((l) => l.id).toList(),
          ru.courses[i].lessons.map((l) => l.id).toList(),
        );
      }
    });

    test('AppStrings возвращает переводы для RU и EN', () {
      final ru = AppStrings.forCode('ru');
      final en = AppStrings.forCode('en');

      expect(ru.tabPath, 'Путь');
      expect(en.tabPath, 'Path');
      expect(ru.tabProfile, 'Профиль');
      expect(en.tabProfile, 'Profile');
      expect(en.isEn, isTrue);
      expect(ru.isEn, isFalse);
    });
  });
}
