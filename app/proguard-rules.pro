# R8 rules of the release build (Pu7-D-15).
# kotlinx.serialization, Retrofit, OkHttp and Room ship their own consumer rules; these keep what they cannot see.

# The contract DTOs are read and written by their serializers only; keep their names for readable crash traces.
-keep,allowoptimization class com.kaamilpay.ussd.agent.api.** { *; }

# Retrofit reads the generic signatures of the GatewayApi methods at run time.
-keepattributes Signature, InnerClasses, EnclosingMethod, RuntimeVisibleAnnotations, AnnotationDefault
-keep,allowobfuscation,allowshrinking interface retrofit2.Call
-keep,allowobfuscation,allowshrinking class retrofit2.Response
-keep,allowobfuscation,allowshrinking class kotlin.coroutines.Continuation
