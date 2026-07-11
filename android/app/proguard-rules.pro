# Proguard rules for Flutter application code shrinking.
# You can add custom rules here.
# For more details, see: https://developer.android.com/studio/build/shrink-code

# Keep Flutter/Dart entrypoints and annotations
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class com.google.firebase.** { *; }
