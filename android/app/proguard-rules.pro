# Сохраняем классы нативных виджетов, планировщика и плагинов при R8-минификации
-keep class com.fitstreak.app.FitStreakWidget { *; }
-keep class com.fitstreak.app.FitStreakWideWidget { *; }
-keep class com.fitstreak.app.WidgetRefreshReceiver { *; }
-keep class com.fitstreak.app.WidgetRefreshWorker { *; }
-keep class es.antonborri.home_widget.** { *; }
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.google.gson.** { *; }


# --- FitStreak: Firebase & Crashlytics R8 keep rules ---
-keep class com.google.firebase.components.ComponentRegistrar { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }
-keep class com.google.firebase.crashlytics.** { *; }
-keep class com.google.firebase.sessions.** { *; }
-keep class io.flutter.plugins.firebase.** { *; }
-dontwarn com.google.firebase.crashlytics.**
-keepattributes SourceFile,LineNumberTable
-keep public class * extends java.lang.Exception