import 'package:hive_flutter/hive_flutter.dart';

/// Единая точка доступа к локальному хранилищу Hive.
/// Бокс открывается один раз при старте приложения в main().
class StorageService {
  static const String boxName = 'fitstreak_box';

  static Future<Box<dynamic>> open() async {
    if (Hive.isBoxOpen(boxName)) {
      return Hive.box<dynamic>(boxName);
    }
    return Hive.openBox<dynamic>(boxName);
  }
}
