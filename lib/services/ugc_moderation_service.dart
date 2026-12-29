import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import 'error_reporter.dart';
import 'storage_service.dart';

const String kUgcHiddenPhotosKey = 'ugc_hidden_photo_uids';
const String kUgcHiddenNamesKey = 'ugc_hidden_name_uids';

@immutable
class UgcModerationState {
  final Set<String> hiddenPhotoUids;
  final Set<String> hiddenNameUids;

  const UgcModerationState({
    this.hiddenPhotoUids = const {},
    this.hiddenNameUids = const {},
  });

  bool isPhotoHidden(String uid) => hiddenPhotoUids.contains(uid);
  bool isNameHidden(String uid) => hiddenNameUids.contains(uid);

  UgcModerationState copyWith({
    Set<String>? hiddenPhotoUids,
    Set<String>? hiddenNameUids,
  }) {
    return UgcModerationState(
      hiddenPhotoUids: hiddenPhotoUids ?? this.hiddenPhotoUids,
      hiddenNameUids: hiddenNameUids ?? this.hiddenNameUids,
    );
  }
}

/// Локальное состояние модерации UGC для Гибридной лиги.
/// Хранится в открытом боксе настроек `fitstreak_prefs` (ADR 0002 / ADR 0012).
class UgcModerationNotifier extends StateNotifier<UgcModerationState> {
  final bool _persistToPrefs;
  final StorageService? _storage;

  UgcModerationNotifier({
    this._persistToPrefs = true,
    this._storage,
  }) : super(const UgcModerationState()) {
    if (_persistToPrefs) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    try {
      final boxCompleter = Completer<dynamic>();
      runZonedGuarded(
        () async {
          try {
            final prefs =
                await (_storage?.openPrefs() ?? StorageService.openPrefsBox());
            if (!boxCompleter.isCompleted) boxCompleter.complete(prefs);
          } catch (e, stack) {
            if (!boxCompleter.isCompleted) {
              boxCompleter.completeError(e, stack);
            }
          }
        },
        (e, stack) {
          if (!boxCompleter.isCompleted) {
            boxCompleter.completeError(e, stack);
          }
        },
      );
      final prefs = await boxCompleter.future;
      final rawPhotos = prefs.get(kUgcHiddenPhotosKey);
      final rawNames = prefs.get(kUgcHiddenNamesKey);
      if (!mounted) return;
      state = UgcModerationState(
        hiddenPhotoUids: rawPhotos is List
            ? rawPhotos.map((e) => e.toString()).toSet()
            : const {},
        hiddenNameUids: rawNames is List
            ? rawNames.map((e) => e.toString()).toSet()
            : const {},
      );
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'UgcModerationNotifier._load');
    }
  }

  Future<void> _persist() async {
    if (!_persistToPrefs) return;
    try {
      final prefs = await (_storage?.openPrefs() ?? StorageService.openPrefsBox());
      await prefs.put(kUgcHiddenPhotosKey, state.hiddenPhotoUids.toList());
      await prefs.put(kUgcHiddenNamesKey, state.hiddenNameUids.toList());
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'UgcModerationNotifier._persist');
    }
  }

  Future<void> toggleHidePhoto(String uid) async {
    if (uid.isEmpty) return;
    final next = Set<String>.from(state.hiddenPhotoUids);
    if (!next.add(uid)) {
      next.remove(uid);
    }
    state = state.copyWith(hiddenPhotoUids: next);
    await _persist();
  }

  Future<void> toggleHideName(String uid) async {
    if (uid.isEmpty) return;
    final next = Set<String>.from(state.hiddenNameUids);
    if (!next.add(uid)) {
      next.remove(uid);
    }
    state = state.copyWith(hiddenNameUids: next);
    await _persist();
  }
}

final ugcModerationProvider =
    StateNotifierProvider<UgcModerationNotifier, UgcModerationState>(
  (ref) => UgcModerationNotifier(storage: ref.watch(storageServiceProvider)),
);

/// Инъектируемый шов запуска внешних ссылок (`mailto:`, политика и т.д.).
final externalUrlLauncherProvider = Provider<Future<bool> Function(Uri uri)>(
  (ref) => (uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e, stack) {
      ErrorReporter.record(e, stack, reason: 'externalUrlLauncher');
      return false;
    }
  },
);
