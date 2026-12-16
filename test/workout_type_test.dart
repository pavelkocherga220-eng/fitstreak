import 'package:flutter_test/flutter_test.dart';

import 'package:fitstreak/models/workout_type.dart';

void main() {
  group('WorkoutType', () {
    test('exposes stable id, legacyRuKey, and localizedName', () {
      expect(WorkoutType.strength.id, 'strength');
      expect(WorkoutType.strength.legacyRuKey, 'Силовая');
      expect(WorkoutType.strength.localizedName(false), 'Силовая');
      expect(WorkoutType.strength.localizedName(true), 'Strength');

      expect(WorkoutType.cardio.id, 'cardio');
      expect(WorkoutType.cardio.legacyRuKey, 'Кардио');
      expect(WorkoutType.cardio.localizedName(false), 'Кардио');
      expect(WorkoutType.cardio.localizedName(true), 'Cardio');

      expect(WorkoutType.yoga.id, 'yoga');
      expect(WorkoutType.yoga.legacyRuKey, 'Йога');
      expect(WorkoutType.yoga.localizedName(false), 'Йога');
      expect(WorkoutType.yoga.localizedName(true), 'Yoga');

      expect(WorkoutType.stretch.id, 'stretch');
      expect(WorkoutType.stretch.legacyRuKey, 'Растяжка');
      expect(WorkoutType.stretch.localizedName(false), 'Растяжка');
      expect(WorkoutType.stretch.localizedName(true), 'Stretch');
    });

    test('tryFromKey parses English IDs and legacy Russian keys case-insensitively', () {
      expect(WorkoutType.tryFromKey('strength'), WorkoutType.strength);
      expect(WorkoutType.tryFromKey('STRENGTH'), WorkoutType.strength);
      expect(WorkoutType.tryFromKey('  Cardio '), WorkoutType.cardio);
      expect(WorkoutType.tryFromKey('yoga'), WorkoutType.yoga);
      expect(WorkoutType.tryFromKey('Stretch'), WorkoutType.stretch);

      expect(WorkoutType.tryFromKey('Силовая'), WorkoutType.strength);
      expect(WorkoutType.tryFromKey('силовая'), WorkoutType.strength);
      expect(WorkoutType.tryFromKey('КАРДИО'), WorkoutType.cardio);
      expect(WorkoutType.tryFromKey('йога'), WorkoutType.yoga);
      expect(WorkoutType.tryFromKey(' Растяжка '), WorkoutType.stretch);

      expect(WorkoutType.tryFromKey(null), isNull);
      expect(WorkoutType.tryFromKey(''), isNull);
      expect(WorkoutType.tryFromKey('   '), isNull);
      expect(WorkoutType.tryFromKey('unknown'), isNull);
    });

    test('fromKey defaults to WorkoutType.strength on unknown or null input', () {
      expect(WorkoutType.fromKey('cardio'), WorkoutType.cardio);
      expect(WorkoutType.fromKey('йога'), WorkoutType.yoga);
      expect(WorkoutType.fromKey(null), WorkoutType.strength);
      expect(WorkoutType.fromKey(''), WorkoutType.strength);
      expect(WorkoutType.fromKey('pilates'), WorkoutType.strength);
    });
  });
}
