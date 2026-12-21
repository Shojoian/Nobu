// CloudStream's `library` module (recloudstream/cloudstream, GPL-3.0), the API CloudStream extensions
// are built against: MainAPI, the load responses, ExtractorApi and its extractors, and the `app`
// HTTP client. It is compiled unmodified from the vendored source, for the JVM only, so the same
// classes CloudStream's desktop build gives extensions are on the host's class path.
//
// The upstream build also targets Android and generates BuildConfig with the buildkonfig plugin;
// neither is needed here, so this build uses only the JVM target and a stand-in BuildConfig
// (src/commonMain), and replaces the JVM WebViewResolver with one that opens the host's web view
// (src/jvmMain). Dependency versions follow upstream's gradle/libs.versions.toml at the
// vendored commit, except Rhino, which the host already ships in a newer, compatible version.

plugins {
    id(libs.plugins.kotlin.multiplatform.get().pluginId)
    id(libs.plugins.kotlin.serialization.get().pluginId)
}

val upstream = rootProject.file("vendor/cloudstream/library/src")

kotlin {
    jvm()

    compilerOptions {
        freeCompilerArgs.add("-Xexpect-actual-classes")
        optIn.addAll(
            "com.lagradost.cloudstream3.InternalAPI",
            "com.lagradost.cloudstream3.Prerelease",
        )
    }

    sourceSets {
        commonMain {
            kotlin.srcDir(upstream.resolve("commonMain/kotlin"))
            dependencies {
                implementation("androidx.annotation:annotation:1.10.0")
                implementation("com.fasterxml.jackson.module:jackson-module-kotlin:2.13.1")
                implementation("org.jsoup:jsoup:1.22.1")
                implementation("org.jetbrains.kotlinx:atomicfu:0.33.0")
                implementation("org.jetbrains.kotlinx:kotlinx-coroutines-core:1.11.0")
                implementation("org.jetbrains.kotlinx:kotlinx-datetime:0.8.0")
                implementation("org.jetbrains.kotlinx:kotlinx-io-core:0.9.1")
                implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.11.0")
                implementation("com.fleeksoft.ksoup:ksoup:0.2.6")
                implementation("io.ktor:ktor-http:3.5.0")
                api("com.github.Blatzar:NiceHttp:0.4.18")
                implementation("org.mozilla:rhino:1.9.2")
                implementation("dev.whyoleg.cryptography:cryptography-core:0.6.0")
                implementation("dev.whyoleg.cryptography:cryptography-provider-optimal:0.6.0")
            }
        }
        val jvmCommonMain by creating {
            dependsOn(commonMain.get())
            kotlin.srcDir(upstream.resolve("jvmCommonMain/kotlin"))
            dependencies {
                implementation(kotlin("reflect"))
                // Exposed: the host gives NewPipe its downloader, as CloudStream's app does.
                api("com.github.teamnewpipe:NewPipeExtractor:v0.26.3")
            }
        }
        jvmMain {
            dependsOn(jvmCommonMain)
            kotlin.srcDir(upstream.resolve("jvmMain/kotlin"))
            // Upstream's JVM WebViewResolver has no web view; src/jvmMain has one that uses the host's.
            kotlin.exclude("**/WebViewResolver.jvm.kt")
        }
    }
}
