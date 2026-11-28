-dontwarn com.stripe.android.pushProvisioning.PushProvisioningActivity$g
-dontwarn com.stripe.android.pushProvisioning.PushProvisioningActivityStarter$Args
-dontwarn com.stripe.android.pushProvisioning.PushProvisioningActivityStarter$Error
-dontwarn com.stripe.android.pushProvisioning.PushProvisioningActivityStarter
-dontwarn com.stripe.android.pushProvisioning.PushProvisioningEphemeralKeyProvider
# Keep Stripe classes
-keep class com.stripe.** { *; }

# ReLinker rules for Flutter
-dontwarn com.getkeepsafe.relinker.ReLinker$Logger
-dontwarn com.getkeepsafe.relinker.ReLinker
-dontwarn com.getkeepsafe.relinker.ReLinkerInstance

# ── Flutter engine — never strip ──────────────────────────────────────────────
-keep class io.flutter.** { *; }
-keep class io.flutter.embedding.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.**

# ── Keep ALL application classes (prevents incomplete APK) ───────────────────
-keep class ** { *; }
-keepclassmembers class ** { *; }
-keepattributes *

# ── Kotlin / coroutines ───────────────────────────────────────────────────────
-keepnames class kotlinx.coroutines.internal.MainDispatcherFactory {}
-keepnames class kotlinx.coroutines.CoroutineExceptionHandler {}
-keepclassmembers class kotlinx.coroutines.** { volatile <fields>; }
-keep class kotlin.** { *; }
-dontwarn kotlin.**

# ── Supabase / Ktor / OkHttp ──────────────────────────────────────────────────
-keep class io.github.jan.supabase.** { *; }
-keep class io.ktor.** { *; }
-dontwarn io.ktor.**
-keep class okhttp3.** { *; }
-dontwarn okhttp3.**
-keep class okio.** { *; }
-dontwarn okio.**

# ── Serialization ─────────────────────────────────────────────────────────────
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod
-keep class kotlinx.serialization.** { *; }
-dontwarn kotlinx.serialization.**

# ── AndroidX / Multidex ───────────────────────────────────────────────────────
-keep class androidx.multidex.** { *; }
-dontwarn androidx.multidex.**
-keep class androidx.** { *; }
-dontwarn androidx.**

# ── Google Play Services ──────────────────────────────────────────────────────
-keep class com.google.** { *; }
-dontwarn com.google.**

# ── App entry point ───────────────────────────────────────────────────────────
-keep class com.example.negelebranch.** { *; }
-keep class com.flutter_template.app.** { *; }

# ── Native libraries — never strip .so files ─────────────────────────────────
-keepclasseswithmembernames class * {
    native <methods>;
}

# ── Prevent removal of any resource or asset ─────────────────────────────────
-keep class **.R
-keep class **.R$* { *; }