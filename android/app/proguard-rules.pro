# ============================================================
# Flutter Core — keep everything
# ============================================================
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.embedding.** { *; }
-dontwarn io.flutter.embedding.**
-keep class **.GeneratedPluginRegistrant { *; }

# ============================================================
# Kotlin
# ============================================================
-keep class kotlin.** { *; }
-keep class kotlin.Metadata { *; }
-dontwarn kotlin.**
-keepclassmembers class **$WhenMappings { <fields>; }
-keepclassmembers class kotlin.Lazy { <methods>; }

# Kotlin coroutines
-keepnames class kotlinx.coroutines.internal.MainDispatcherFactory {}
-keepnames class kotlinx.coroutines.CoroutineExceptionHandler {}
-keepclassmembers class kotlinx.coroutines.** { volatile <fields>; }
-dontwarn kotlinx.coroutines.**
-keep class kotlinx.coroutines.** { *; }

# Kotlin serialization
-keepattributes *Annotation*, InnerClasses
-dontnote kotlinx.serialization.AnnotationsKt
-keepclassmembers class kotlinx.serialization.json.** { *** Companion; }
-keepclasseswithmembers class kotlinx.serialization.** { kotlinx.serialization.KSerializer serializer(...); }
-keep class kotlinx.serialization.** { *; }
-dontwarn kotlinx.serialization.**

# ============================================================
# Supabase / Ktor / OkHttp / Okio
# ============================================================
-keep class io.github.jan.supabase.** { *; }
-dontwarn io.github.jan.supabase.**
-dontwarn io.ktor.**
-keep class io.ktor.** { *; }
-dontwarn okhttp3.**
-keep class okhttp3.** { *; }
-keep interface okhttp3.** { *; }
-dontwarn okio.**
-keep class okio.** { *; }
-keep class com.squareup.okhttp3.** { *; }

# ============================================================
# Google Sign-In / Play Services
# ============================================================
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**
-keep class com.google.android.gms.auth.** { *; }
-keep class com.google.android.gms.common.** { *; }
-keep class com.google.android.gms.tasks.** { *; }
-keep class com.google.android.gms.signin.** { *; }

# ============================================================
# Google Fonts / Material
# ============================================================
-keep class com.google.android.material.** { *; }
-dontwarn com.google.android.material.**

# ============================================================
# Share Plus
# ============================================================
-keep class dev.fluttercommunity.plus.share.** { *; }
-dontwarn dev.fluttercommunity.plus.share.**

# ============================================================
# Connectivity Plus
# ============================================================
-keep class dev.fluttercommunity.plus.connectivity.** { *; }
-dontwarn dev.fluttercommunity.plus.connectivity.**

# ============================================================
# Path Provider
# ============================================================
-keep class io.flutter.plugins.pathprovider.** { *; }
-dontwarn io.flutter.plugins.pathprovider.**

# ============================================================
# Shared Preferences
# ============================================================
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-dontwarn io.flutter.plugins.sharedpreferences.**

# ============================================================
# Cached Network Image / Glide
# ============================================================
-keep public class * implements com.bumptech.glide.module.GlideModule
-keep class * extends com.bumptech.glide.module.AppGlideModule { <init>(...); }
-keep public enum com.bumptech.glide.load.ImageHeaderParser$** {
  **[] $VALUES;
  public *;
}
-dontwarn com.bumptech.glide.**

# ============================================================
# Multidex
# ============================================================
-keep class androidx.multidex.** { *; }

# ============================================================
# General AndroidX
# ============================================================
-keep class androidx.** { *; }
-dontwarn androidx.**
-keep class android.** { *; }

# ============================================================
# Flutter SVG / XML parsing
# ============================================================
-keep class org.xmlpull.** { *; }
-dontwarn org.xmlpull.**

# ============================================================
# Dio HTTP client
# ============================================================
-keep class com.squareup.retrofit2.** { *; }
-dontwarn com.squareup.retrofit2.**

# ============================================================
# fl_chart
# ============================================================
-keep class com.github.mikephil.** { *; }
-dontwarn com.github.mikephil.**

# ============================================================
# Fluttertoast
# ============================================================
-keep class io.github.ponnamkarthik.toast.** { *; }
-dontwarn io.github.ponnamkarthik.toast.**

# ============================================================
# GoRouter / Navigation
# ============================================================
-keep class com.google.accompanist.** { *; }

# ============================================================
# General keep rules
# ============================================================
-keepattributes SourceFile,LineNumberTable
-keepattributes Signature
-keepattributes Exceptions
-keepattributes *Annotation*
-keep public class * extends java.lang.Exception
-keep class * extends java.lang.RuntimeException { *; }

# ============================================================
# Suppress common warnings
# ============================================================
-dontwarn java.lang.invoke.**
-dontwarn javax.annotation.**
-dontwarn org.conscrypt.**
-dontwarn org.bouncycastle.**
-dontwarn org.openjsse.**
-dontwarn sun.misc.**
-dontwarn java.nio.file.**
-dontwarn org.codehaus.mojo.**