# Keep rules for release builds (R8 is disabled in build.gradle.kts; file kept so tooling that references it succeeds)
-keep class io.flutter.** { *; }
-keep class com.exclipseos.** { *; }
-dontwarn com.google.android.play.core.**
