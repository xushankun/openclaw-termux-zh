# ---------------------------------------------------------------------------
# R8 rules for the OpenClaw Android app.
#
# The Flutter Gradle plugin already injects proguard-android-optimize.txt and
# flutter_proguard_rules.pro (which keeps FlutterPlugin implementations) and
# adds this file when it exists. Only library-specific gaps are filled here:
# anything resolved by JNI symbol name, by Class.forName, or by ServiceLoader
# cannot be seen by R8's static analysis.
# ---------------------------------------------------------------------------

# zstd-jni: every entry point is a JNI native method bound to libzstd-jni.so.
-keep class com.github.luben.zstd.** { *; }
-dontwarn com.github.luben.zstd.**

# Apache Commons Compress resolves optional codecs through ServiceLoader
# (META-INF/services) and probes for them by class name at runtime. The
# bootstrap archive extractor relies on the tar/xz/zstd codecs, so keep the
# provider surface intact instead of letting R8 prune it.
-keep class org.apache.commons.compress.** { *; }
-dontwarn org.apache.commons.compress.**
-dontwarn org.tukaani.xz.**

# usb_serial reflects on android.app.ActivityThread to obtain the launch token
# used for the USB permission PendingIntent. The plugin is small, so keep its
# surface verbatim rather than rely on that call path staying reflection-free.
-keep class dev.bessems.usbserial.** { *; }

# Native method names must survive obfuscation for any bundled .so.
-keepclasseswithmembernames class * {
    native <methods>;
}
