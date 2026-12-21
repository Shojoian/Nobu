# CloudStream live test

Branch: feature/cloudstream at 8f2f8ec, Mon Dec 21 15:47:32 UTC 2026

## Build errors
```
e: file:///home/runner/work/Nobu/Nobu/Nobuyomi/ExtensionHost/host/src/main/kotlin/com/lagradost/cloudstream3/utils/DataStore.kt:47:70 This API is marked as internal and should not be used by extensions. Using it could cause catastrophic build or runtime errors and may be changed or removed at any time.
e: file:///home/runner/work/Nobu/Nobu/Nobuyomi/ExtensionHost/host/src/main/kotlin/com/lagradost/cloudstream3/utils/DataStore.kt:55:22 This API is marked as internal and should not be used by extensions. Using it could cause catastrophic build or runtime errors and may be changed or removed at any time.

> Task :host:compileKotlin FAILED

[Incubating] Problems report is available at: file:///home/runner/work/Nobu/Nobu/Nobuyomi/ExtensionHost/build/reports/problems/problems-report.html

--
* What went wrong:
Execution failed for task ':host:compileKotlin' (registered by plugin 'org.jetbrains.kotlin.jvm').
> A failure occurred while executing org.jetbrains.kotlin.compilerRunner.btapi.BuildToolsApiCompilationWork
   > Kotlin compiler: OPT_IN_USAGE_ERROR
--
BUILD FAILED in 1m 18s
12 actionable tasks: 12 executed
```
