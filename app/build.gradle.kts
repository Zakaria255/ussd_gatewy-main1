import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
    alias(libs.plugins.ksp)
}

// Server address (Pu7-D-2). Debug: local.properties (git-ignored), default the emulator's view of this PC.
// Release: the Gradle property ussd.gateway.baseUrl (gradle.properties, ~/.gradle/gradle.properties or -P), https only.
val defaultDebugBaseUrl = "http://10.0.2.2:8087/api/ussd/v1/"
val localProperties = Properties()
val localPropertiesFile = rootProject.file("local.properties")
if (localPropertiesFile.exists()) {
    localPropertiesFile.inputStream().use { localProperties.load(it) }
}
val debugBaseUrl = withTrailingSlash(localProperties.getProperty("ussd.gateway.baseUrl") ?: defaultDebugBaseUrl)
val releaseBaseUrl = withTrailingSlash(providers.gradleProperty("ussd.gateway.baseUrl").orNull.orEmpty().trim())

fun withTrailingSlash(url: String): String {
    if (url.isEmpty() || url.endsWith("/")) {
        return url
    }
    return "$url/"
}

// Release signing: a keystore the release owner creates; the four values live outside the repository (~/.gradle/gradle.properties).
val signingStoreFile = providers.gradleProperty("kpu.agent.signing.storeFile").orNull

android {
    namespace = "com.kaamilpay.ussd.agent"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.kaamilpay.ussd.agent"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "1.0.0"
    }

    signingConfigs {
        if (signingStoreFile != null) {
            create("release") {
                storeFile = file(signingStoreFile)
                storePassword = providers.gradleProperty("kpu.agent.signing.storePassword").orNull
                keyAlias = providers.gradleProperty("kpu.agent.signing.keyAlias").orNull
                keyPassword = providers.gradleProperty("kpu.agent.signing.keyPassword").orNull
            }
        }
    }

    buildTypes {
        debug {
            buildConfigField("String", "GATEWAY_BASE_URL", "\"$debugBaseUrl\"")
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            buildConfigField("String", "GATEWAY_BASE_URL", "\"$releaseBaseUrl\"")
            if (signingStoreFile != null) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            isReturnDefaultValues = true
            all {
                it.useJUnitPlatform()
                it.maxHeapSize = "768m"
                it.testLogging {
                    events("failed")
                    exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.SHORT
                }
            }
        }
    }

    lint {
        abortOnError = true
        warningsAsErrors = false
        checkDependencies = false
    }
}

ksp {
    arg("room.schemaLocation", "$projectDir/schemas")
}

// AC-1: a release build with an http:// (or no) server address fails with a clear message.
val verifyReleaseGatewayUrl by tasks.registering {
    val url = releaseBaseUrl
    doLast {
        if (!url.startsWith("https://")) {
            throw GradleException(
                "Release build refused: https required. ussd.gateway.baseUrl must start with https:// " +
                    "(found '$url'). Set it in gradle.properties or with -Pussd.gateway.baseUrl=https://..."
            )
        }
    }
}

tasks.configureEach {
    if (name == "preReleaseBuild") {
        dependsOn(verifyReleaseGatewayUrl)
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.lifecycle.service)
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.room.runtime)
    implementation(libs.androidx.room.ktx)
    ksp(libs.androidx.room.compiler)
    implementation(libs.androidx.security.crypto)
    implementation(libs.retrofit)
    implementation(libs.retrofit.kotlinx.serialization)
    implementation(libs.okhttp)
    implementation(libs.kotlinx.serialization.json)
    implementation(libs.kotlinx.coroutines.android)

    testImplementation(libs.junit.jupiter)
    testImplementation(libs.kotlinx.coroutines.test)
    testImplementation(libs.okhttp.mockwebserver)
    testImplementation(libs.junit4)
    testImplementation(libs.robolectric)
    testImplementation(libs.androidx.test.core)
    testRuntimeOnly(libs.junit.vintage.engine)
    testRuntimeOnly(libs.junit.platform.launcher)
}
