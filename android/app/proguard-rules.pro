# Keep kotlinx.serialization generated serializers
-keepattributes *Annotation*, InnerClasses
-dontnote kotlinx.serialization.SerializationKt
-keepclassmembers class kotlinx.serialization.json.** {
    *** Companion;
}
-keepclasseswithmembers class kotlinx.serialization.json.** {
    kotlinx.serialization.KSerializer serializer(...);
}
-keep,includedescriptorclasses class com.echominutes.android.**$$serializer { *; }
-keepclassmembers class com.echominutes.android.** {
    *** Companion;
}
-keepclasseswithmembers class com.echominutes.android.** {
    kotlinx.serialization.KSerializer serializer(...);
}
