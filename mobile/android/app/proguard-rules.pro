# OneLedger Android Release R8 / ProGuard 规则
# 重点防止端侧离线 ML Kit 中文 OCR 及 Firebase ComponentRegistrar 构造函数在 Release 构建中被裁剪。

# 保留 Firebase ComponentRegistrar 实现类及其无参构造函数（供 MlKitComponentDiscoveryService 反射实例化）
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
    public *;
}
-keep class com.google.firebase.components.** { *; }

# 保留 ML Kit 核心上下文、初始化 Provider、中文 OCR 识别器与配置项
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_bundled_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_common.** { *; }
-keep class com.google.android.libraries.vision.visionkit.** { *; }

# 保留 JNI / Native 层反射访问的类与成员
-keep @com.google.android.apps.common.proguard.UsedByNative class * { *; }
-keepclassmembers class * {
    @com.google.android.apps.common.proguard.UsedByNative *;
}

# 抑制可选依赖与未引用内部注解产生的 R8 警告
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.libraries.vision.**
-dontwarn com.google.android.apps.common.proguard.**
-dontwarn com.google.android.gms.internal.mlkit_vision_text_bundled_common.**
