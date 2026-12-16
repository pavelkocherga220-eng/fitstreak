import 'dart:io';
import 'dart:math';

import 'package:fitstreak/config/legal_config.dart';
import 'package:fitstreak/logic/quest_logic.dart';
import 'package:fitstreak/logic/workout_session_logic.dart';
import 'package:fitstreak/models/daily_quest.dart';
import 'package:fitstreak/models/streak_state.dart';
import 'package:fitstreak/models/workout_session.dart';
import 'package:fitstreak/providers/streak_cloud_sync.dart';
import 'package:fitstreak/services/ad_service.dart';
import 'package:fitstreak/services/error_reporter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:package_info_plus/package_info_plus.dart';

class _FakeConsent implements AdConsentDelegate {
  _FakeConsent({this.canRequest = true, this.updateThrows = false,
      this.privacy = PrivacyOptionsRequirementStatus.notRequired});
  final bool canRequest;
  final bool updateThrows;
  final PrivacyOptionsRequirementStatus privacy;
  final calls = <String>[];

  @override
  Future<void> requestConsentInfoUpdate(ConsentRequestParameters params) async {
    calls.add('update');
    if (updateThrows) throw StateError('ump');
  }

  @override
  Future<FormError?> loadAndShowConsentFormIfRequired() async {
    calls.add('form');
    return null;
  }

  @override
  Future<bool> canRequestAds() async {
    calls.add('can');
    return canRequest;
  }

  @override
  Future<PrivacyOptionsRequirementStatus> getPrivacyOptionsRequirementStatus() async =>
      privacy;

  @override
  Future<FormError?> showPrivacyOptionsForm() async {
    calls.add('privacy');
    return null;
  }

  @override
  Future<void> initializeMobileAds() async => calls.add('init');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('UMP GDPR', () {
    tearDown(AdService.resetForTest);

    test('consent before MobileAds init', () async {
      final f = _FakeConsent();
      AdService.configureForTest(delegate: f, adsSupportedOverride: true);
      expect(await AdService.init(), isTrue);
      expect(f.calls, ['update', 'form', 'can', 'init']);
    });

    test('no init without consent', () async {
      final f = _FakeConsent(canRequest: false);
      AdService.configureForTest(delegate: f, adsSupportedOverride: true);
      expect(await AdService.init(), isFalse);
      expect(f.calls, isNot(contains('init')));
    });

    test('update failure still checks cached consent', () async {
      final f = _FakeConsent(updateThrows: true);
      AdService.configureForTest(delegate: f, adsSupportedOverride: true);
      expect(await AdService.gatherConsent(), isTrue);
      expect(f.calls, contains('can'));
    });

    test('privacy options required', () async {
      final f = _FakeConsent(privacy: PrivacyOptionsRequirementStatus.required);
      AdService.configureForTest(delegate: f, adsSupportedOverride: true);
      await AdService.init();
      expect(AdService.isPrivacyOptionsRequired, isTrue);
      await AdService.showPrivacyOptionsForm();
      expect(f.calls, contains('privacy'));
    });

    test('unsupported store skips everything', () async {
      final f = _FakeConsent();
      AdService.configureForTest(delegate: f, adsSupportedOverride: false);
      expect(await AdService.init(), isFalse);
      expect(f.calls, isEmpty);
    });
  });

  group('services hygiene', () {
    test('no debugPrint in lib/services', () {
      for (final e in Directory('lib/services').listSync()) {
        if (e is File &&
            e.path.endsWith('.dart') &&
            !e.path.endsWith('error_reporter.dart')) {
          expect(e.readAsStringSync().contains('debugPrint('), isFalse,
              reason: e.path);
        }
      }
    });

    test('ErrorReporter safe without Firebase', () {
      expect(() => ErrorReporter.log('x'), returnsNormally);
      expect(() => ErrorReporter.record('e', null), returnsNormally);
    });

    test('dead ARB removed', () {
      expect(File('l10n.yaml').existsSync(), isFalse);
      expect(File('lib/l10n/app_localizations.dart').existsSync(), isFalse);
    });
  });

  group('LegalConfig version', () {
    tearDown(LegalConfig.resetVersionForTest);

    test('dynamic version', () async {
      await LegalConfig.loadAppVersion(
        loader: () async => PackageInfo(
          appName: 'FitStreak',
          packageName: 'com.fitstreak.app',
          version: '1.2.3',
          buildNumber: '42',
        ),
      );
      expect(LegalConfig.appVersion, '1.2.3');
      expect(LegalConfig.displayVersion, '1.2.3 (42)');
      expect(LegalConfig.bugReportUri.queryParameters['subject'],
          contains('1.2.3 (42)'));
    });

    test('fallback on failure', () async {
      await LegalConfig.loadAppVersion(loader: () async => throw StateError('x'));
      expect(LegalConfig.appVersion, '1.0.0');
    });
  });

  group('decomposed logic', () {
    test('quests', () {
      final q = generateDailyQuests(
        workoutTypes: const ['Силовая'],
        random: Random(1),
      );
      expect(q.length, 3);
      final claimed = collectUnclaimedChestRewards([
        DailyQuest(
          id: 'a',
          title: 'a',
          xpReward: 50,
          isCompleted: true,
          chestRarity: ChestRarity.common,
        ),
      ], Random(1));
      expect(claimed.xp, 50);
      expect(claimed.gems, inInclusiveRange(10, 20));
      final now = DateTime(2026, 12, 16, 10);
      final res = evaluateDailyQuests(
        quests: [DailyQuest(id: 'double', title: 'd', xpReward: 150)],
        sessions: [
          WorkoutSession(date: now, type: 'Кардио', durationSeconds: 60),
          WorkoutSession(date: now, type: 'Кардио', durationSeconds: 60),
        ],
        now: now,
      );
      expect(res.changed, isTrue);
      expect(res.quests.single.isCompleted, isTrue);
    });

    test('workout session logic', () {
      final now = DateTime(2026, 12, 16, 23);
      final out = applyFinishedWorkout(
        state: const StreakState(),
        seconds: 120,
        note: '',
        type: 'Кардио',
        now: now,
        weekStart: DateTime(2026, 12, 14),
      );
      expect(out.state.streakCount, 1);
      expect(out.state.sessions.length, 1);
      final ach = evaluateAchievements(
        state: out.state,
        achievements: defaultAchievements,
        now: now,
      );
      expect(ach.secretUnlocked, contains('night_owl'));
      final back = applyDeletedSession(
        state: out.state,
        target: out.state.sessions.first,
        now: now,
        currentWeek: DateTime(2026, 12, 14),
        defaultWorkoutTypes: const ['Кардио'],
      );
      expect(back!.sessions, isEmpty);
    });

    test('cloud sync payload', () {
      final p = StreakCloudSync.buildClientCloudPayload(
        const StreakState(xp: 99),
        isCreate: false,
      );
      expect(p.containsKey('xp'), isFalse);
      expect(StreakCloudSync.safeDivision('zzz'), 'bronze');
    });
  });
}
