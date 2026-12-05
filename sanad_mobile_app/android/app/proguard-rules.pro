# Flutter & Sanad Healthcare R8 / ProGuard rules
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod

# Native Sanad entrypoints, foreground services, widget & direct-boot receivers
-keep class eg.gov.sanad.healthcare.** { *; }

# Flutter embedding & plugin registrants
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keepclassmembers class * {
    @androidx.annotation.Keep *;
}

# flutter_local_notifications (scheduled alarm serialization & receivers)
-keep class com.dexterous.flutterlocalnotifications.** { *; }

# LiveKit & WebRTC
-keep class io.livekit.** { *; }
-keep class org.webrtc.** { *; }
-dontwarn org.webrtc.**

# Biometric & SQLite native bindings
-keep class androidx.biometric.** { *; }
-keep class org.sqlite.** { *; }
-dontwarn org.sqlite.**
