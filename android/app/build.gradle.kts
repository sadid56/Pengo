plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    implementation("org.apache.commons:commons-compress:1.28.0")
    implementation(project(":lorie"))
    implementation(files("../vendor/native/compositor.aar"))
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.11.0")
    implementation("androidx.appcompat:appcompat:1.8.0")
}

android {
    namespace = "dev.pengo.app"
    compileSdk = 37

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    buildFeatures { buildConfig = true }

    defaultConfig {
        val manifestKey = providers.environmentVariable("LM_ROOTFS_PUBLIC_KEY").orNull.orEmpty()
        require(manifestKey.matches(Regex("[A-Za-z0-9+/=]*"))) { "Invalid rootfs public key" }
        buildConfigField("String", "ROOTFS_PUBLIC_KEY", "\"$manifestKey\"")
        applicationId = "dev.pengo.app"
        minSdk = 28
        targetSdk = 37
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // The bundled Linux images and runtime have no ChromeOS x86 equivalent.
        //noinspection ChromeOsAbiSupport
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
            // PRoot and the compositor are ARM64-only. Flutter plugins may add other ABIs.
            excludes += setOf("**/armeabi-v7a/**", "**/x86/**", "**/x86_64/**")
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
