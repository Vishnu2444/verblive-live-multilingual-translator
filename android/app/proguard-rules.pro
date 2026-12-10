# LiveLingo ProGuard / R8 rules
-keep class com.livelingo.livelingo.** { *; }
-keep class com.k2fsa.sherpa.onnx.** { *; }
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}
-dontwarn javax.naming.**
-dontwarn org.slf4j.**
-dontwarn org.conscrypt.**
-dontwarn org.bouncycastle.**
-dontwarn org.openjsse.**
-dontwarn org.apache.commons.compress.**

