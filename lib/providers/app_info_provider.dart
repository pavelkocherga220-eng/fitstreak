import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/legal_config.dart';

/// Провайдер актуальной версии приложения для экрана профиля и обратной связи.
final appVersionProvider = FutureProvider<String>(
  (ref) => LegalConfig.loadAppVersion(),
);
