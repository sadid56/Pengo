// fwcd scans every Android variant, including plugin and vendor modules.
// Its embedded Kotlin 2.1 compiler reads metadata through 2.2 only.
val fwcdClasspath = gradle.startParameter.taskNames.singleOrNull()
    ?.substringAfterLast(':') == "kotlinLSPProjectDeps"

allprojects {
    if (fwcdClasspath) {
        configurations.configureEach {
            resolutionStrategy.force("org.jetbrains.kotlin:kotlin-stdlib:2.2.10")
            // This Dart-only dependency's generated Android jar also uses 2.4 metadata.
            if (project.path == ":app") {
                exclude(module = "shared_preferences_android")
            }
            // The editor needs Flutter's embedding classes, not native engine binaries.
            for (abi in listOf("armeabi_v7a", "arm64_v8a", "x86_64")) {
                for (mode in listOf("debug", "profile", "release")) {
                    exclude(group = "io.flutter", module = "${abi}_$mode")
                }
            }
        }
    }

    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
