# MyWallet release shrinking rules.
#
# flutter_local_notifications keeps scheduled reminders as JSON through Gson
# (2.8.9, which ships no shrinker rules). Without these rules R8 strips the
# generic type of its TypeToken classes and renames the model fields, so
# reading the saved reminders throws "Missing type parameter" and the app
# crashes: when reminders are synced, when one fires in the background and
# after a reboot or an update.

-keepattributes Signature
-keepattributes *Annotation*
-keepattributes EnclosingMethod,InnerClasses

# Gson: keep TypeToken and every subclass with its generic signature.
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep public class * implements java.lang.reflect.Type
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}
-dontwarn com.google.gson.**

# The plugin's models are stored by field name: keep the names stable from
# one build to the next so saved reminders still load after an update.
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-dontwarn com.dexterous.flutterlocalnotifications.**
