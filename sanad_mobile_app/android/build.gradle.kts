allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    val builtInKotlin =
        findProperty("android.builtInKotlin")?.toString()?.toBooleanStrictOrNull() ?: true
    if (!builtInKotlin && project.name == "file_picker") {
        // file_picker 11.x skips KGP when AGP >= 9 expecting built-in Kotlin, while Flutter's
        // regex detector sees its guarded `apply plugin` and skips auto-applying KGP.
        pluginManager.withPlugin("com.android.library") {
            if (!pluginManager.hasPlugin("org.jetbrains.kotlin.android")) {
                pluginManager.apply("org.jetbrains.kotlin.android")
            }
            extensions.configure(
                org.jetbrains.kotlin.gradle.dsl.KotlinAndroidProjectExtension::class.java
            ) {
                compilerOptions {
                    jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
                }
            }
        }
    }
    pluginManager.withPlugin("com.android.library") {
        // Ensure legacy plugins with hardcoded older compileSdk (e.g., livekit_client at 34)
        // satisfy dependencies that require Android SDK >= 36 (e.g., flutter_webrtc).
        extensions.configure(com.android.build.api.variant.LibraryAndroidComponentsExtension::class.java) {
            finalizeDsl { extension ->
                if (extension.compileSdkPreview == null && (extension.compileSdk ?: 0) < 36) {
                    extension.compileSdk = 36
                }
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
