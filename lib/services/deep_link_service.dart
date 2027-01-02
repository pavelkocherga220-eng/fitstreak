import 'dart:async';

/// Идентификаторы переходов из уведомлений и виджета рабочего стола.
const String kPayloadDailyLesson = 'daily_lesson';
const String kPayloadRescue2Min = 'rescue_2min';
const String kPayloadWinBack = 'win_back';
const String kPayloadTrialReminder = 'trial_reminder';
const String kPayloadHomeWidget = 'home_widget';
const String kPayloadGoals = 'goals';
const String kPayloadLeague = 'league';

/// Шина deep-link переходов с буферизацией события холодного старта.
class DeepLinkService {
  static String? _pendingPayload;
  static final StreamController<String> _controller =
      StreamController<String>.broadcast();

  static Stream<String> get stream => _controller.stream;

  /// Публикует payload: если слушателей ещё нет (холодный старт), сохраняет до инициализации UI.
  static void emit(String payload) {
    final trimmed = payload.trim();
    if (trimmed.isEmpty) return;
    if (_controller.hasListener) {
      _pendingPayload = null;
      _controller.add(trimmed);
    } else {
      _pendingPayload = trimmed;
    }
  }

  /// Забирает отложенный payload (если есть) и очищает буфер.
  static String? consumePending() {
    final value = _pendingPayload;
    _pendingPayload = null;
    return value;
  }

  /// Сбрасывает сохранённый payload для изоляции в тестах.
  static void resetForTest() {
    _pendingPayload = null;
  }
}
