# Contributing to Nobuyomi

## Local setup

```bash
git clone --recurse-submodules https://github.com/Shojoian/Nobu.git
open Nobu/Nobuyomi.xcodeproj
```

Xcode fetches the Swift packages pinned in `Package.resolved`. A paid Apple Developer Program
membership isn't needed for simulator development or the unsigned CI builds.

The extension host (`ExtensionHost/`) is a Kotlin/JVM project; build and test it with any JDK 21+
(`./gradlew :host:installDist`). See `ExtensionHost/README.md`, and `docs/ARCHITECTURE.md` for how the
parts fit together.

The module runtime (`ModuleRuntime/`), which runs JavaScript and TypeScript extensions, is plain
JavaScript: `npm ci && npm test`, and `npm run build` after a change, committing the rebuilt
`Nobuyomi/ExtensionRuntime/ModuleRuntime.js.txt` with it. See `ModuleRuntime/README.md`.

### No extensions or repositories

Nothing in this repository names, links to, bundles or downloads an extension, an extension repository
or a site extensions read: not in code, comments, tests, docs, workflows or release notes. Test with
extensions you installed yourself; `ExtensionHost/host-data` is ignored by git.

### Linting

SwiftLint runs in the Xcode build, in a pre-commit hook and in CI, which treats warnings as errors.
Install the hook once per clone:

```bash
brew install lefthook swiftlint
lefthook install
```

## Changes

Branch from `main`, keep each pull request focused, and let GitHub Actions pass before merging.

## Signing

CI builds with code signing disabled. To run on a device, set your team in Xcode and leave that
change uncommitted: CI rejects a `DEVELOPMENT_TEAM` value in `project.pbxproj` or an `.xcconfig`.

## Strings

Write new strings as described in `docs/LOCALIZATION.md` and keep the String Catalog in sync.
