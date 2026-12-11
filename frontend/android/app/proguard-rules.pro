# Flutter Wrapper & MainActivity
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class gov.doca.parakh.** { *; }

# Keep Google Play Services / Camera / Biometric / OkHttp reflection targets if present
-dontwarn com.google.android.play.core.**
-dontwarn javax.annotation.**
-dontwarn org.conscrypt.**
