plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    implementation("org.apache.commons:commons-compress:1.28.0")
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

    buildFeatures { buildConfig = true }

    defaultConfig {
        val manifestKey = providers.environmentVariable("LM_ROOTFS_PUBLIC_KEY").orNull.orEmpty()
        require(manifestKey.matches(Regex("[A-Za-z0-9+/=]*"))) { "Invalid rootfs public key" }
        buildConfigField("String", "ROOTFS_PUBLIC_KEY", "\"$manifestKey\"")
        applicationId = "dev.linuxmobile.app"
        minSdk = 28
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        ndk {
            abiFilters += listOf("arm64-v8a")
        }
    }

    sourceSets {
        getByName("main") {
            assets.directories.add("../../scripts/runtime")
            assets.directories.add("../vendor/native/assets")
            jniLibs.directories.add("../vendor/native/jniLibs")
        }
    }

    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    signingConfigs {
        create("production") {
            storeFile = System.getenv("LM_KEYSTORE_PATH")?.let { file(it) }
            storePassword = System.getenv("LM_STORE_PASSWORD")
            keyAlias = System.getenv("LM_KEY_ALIAS")
            keyPassword = System.getenv("LM_KEY_PASSWORD")
        }
    }

    buildTypes {
        release {
            proguardFiles("native-rules.pro")
            signingConfig = signingConfigs.getByName("production")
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
