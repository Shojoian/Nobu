// Nobuyomi extension host: runs Mihon/Tachiyomi manga extensions and Aniyomi anime extensions on a
// plain JVM, so the same JAR can later run inside the iOS app's embedded (interpreter-only) JVM.
//
// CloudStream (recloudstream/cloudstream) is vendored the same way under vendor/cloudstream: its
// `library` module, which CloudStream extensions are built against, is compiled from source (see
// cloudstream/build.gradle.kts) so CloudStream extensions can run here too.
//
// Suwayomi-Server is vendored as a git submodule under vendor/suwayomi and is compiled from source
// without modification: its AndroidCompat layer is included as-is, and selected server files are
// synced into the host module (see host/build.gradle.kts).

pluginManagement {
    repositories {
        gradlePluginPortal()
        mavenCentral()
        google()
    }
}

val suwayomiDir = file("vendor/suwayomi")
check(suwayomiDir.resolve("AndroidCompat").isDirectory) {
    "vendor/suwayomi is missing. Run: git submodule update --init"
}

val cloudstreamDir = file("vendor/cloudstream")
check(cloudstreamDir.resolve("library/src/commonMain").isDirectory) {
    "vendor/cloudstream is missing. Run: git submodule update --init"
}

dependencyResolutionManagement {
    versionCatalogs {
        // Reuse Suwayomi's catalog so AndroidCompat builds with exactly the versions it expects.
        create("libs") {
            from(files("vendor/suwayomi/gradle/libs.versions.toml"))
        }
    }
    repositories {
        mavenCentral()
        google()
        // Same repositories Suwayomi's root build declares for all of its projects.
        // Android's stubs, at the android-jar branch's commit of Nov 21 2026. The branch republishes
        // the same 1.0.0 version as AndroidCompat grows (Dec 22 2026 took MotionEvent out), so the
        // pinned AndroidCompat in vendor/suwayomi needs the stubs from its own time.
        maven("https://github.com/Suwayomi/Suwayomi-Server/raw/8d4db0594605e6567a39e4537564d9b5e7e90b7e/")
        maven("https://jitpack.io")
        maven("https://jogamp.org/deployment/maven")
        maven("https://packages.jetbrains.team/maven/p/ij/intellij-dependencies")
    }
}

enableFeaturePreview("TYPESAFE_PROJECT_ACCESSORS")

rootProject.name = "NobuyomiExtensionHost"

// Project paths match Suwayomi's so its build scripts' `projects.androidCompat.config` accessor resolves.
include(":AndroidCompat")
project(":AndroidCompat").projectDir = suwayomiDir.resolve("AndroidCompat")
include(":AndroidCompat:Config")
project(":AndroidCompat:Config").projectDir = suwayomiDir.resolve("AndroidCompat/Config")

// CloudStream's extension library (GPL-3.0), compiled from the vendored source for the JVM.
include(":cloudstream")

include(":host")
