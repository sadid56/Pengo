plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

dependencies {
    implementation(project(":lorie"))
    implementation(files("../vendor/native/compositor.aar"))
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    implementation("androidx.appcompat:appcompat:1.7.1")
}

android {
    namespace = "dev.linuxmobile.app"
    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "dev.linuxmobile.app"
        minSdk = 28
        targetSdk = 34
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        ndk {
            abiFilters += listOf("arm64-v8a")
        }
    }

    sourceSets {
        getByName("main") {
            assets.directories.add("../../scripts")
            assets.directories.add("../vendor/native/assets")
            jniLibs.directories.add("../vendor/native/jniLibs")
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    buildTypes {
        release {
            proguardFiles("native-rules.pro")
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

// fwcd Kotlin Language Server 1.3.13 embeds Kotlin 2.1 and cannot read
// 2.4 stdlib metadata. Only adjust its standalone dependency query.
if (gradle.startParameter.taskNames.singleOrNull()?.substringAfterLast(':') == "kotlinLSPProjectDeps") {
    configurations.configureEach {
        resolutionStrategy.force("org.jetbrains.kotlin:kotlin-stdlib:2.2.21")
    }
}
