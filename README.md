# Disk Doctor

**Know your storage. Reclaim your space.**

Disk Doctor is a lightweight macOS menu bar app that shows where your disk space goes and helps you clean it safely. It is built for developers, whose caches, build outputs and dependencies pile up without anyone noticing.

It is native SwiftUI in a single source file, with no dependencies, no analytics and no network access.

## Features

**Menu bar.** Shows your available space at a glance. The icon changes when storage gets low or critical, and you can display available GB, percentage used, or just the icon.

**Overview.** Shows available storage with a clear status, a segmented bar that breaks down what's using the disk, how much is safe to clean right now, and how much you've recovered so far. A daily snapshot records how your storage changes over time and points out which categories are growing.

**Explore.** Browse any folder sorted by size, switch to *Large files* to find anything over 200 MB, and reveal items in Finder.

**Cleanup.** Every item has a readable name, a safety label, the reason it's listed, its location and when it last changed.

| Label | Meaning | Preselected |
| --- | --- | --- |
| **Safe to clean** | Caches and logs that apps or tools re-create automatically | Yes |
| **Review** | Things you might still want, such as downloads, archives, emulators, inactive projects and the Trash | No |

Before anything is removed, Disk Doctor shows exactly what will be **deleted permanently** and what will be **moved to Trash**. Afterwards it reports the space that was actually recovered, measured by macOS.

**Developer cleanup** covers:

- Xcode: DerivedData, Archives, device support files and the documentation cache
- Simulator caches and runtime data
- CocoaPods, npm, pnpm, Yarn and Gradle caches
- Android build cache and emulators, the Unity package cache, and Podman containers
- Old VS Code extension versions
- `node_modules` and Unity `Library` folders in projects untouched for weeks

**Never offered for cleanup:** iCloud and sync state, `~/.claude`, your project source files, and messaging app account data.

## Requirements

macOS 14 Sonoma or later, on Apple Silicon or Intel.

## Install

### Download a release

1. Download `DiskDoctor-<version>.zip` from [Releases](https://github.com/swaraadam/DiskDoctor/releases/latest).
2. Unzip it and move **DiskDoctor.app** to **Applications**.
3. Releases are ad-hoc signed but not notarized yet, so macOS may block the first launch. Right-click the app and choose **Open**, or run:

   ```bash
   xattr -dr com.apple.quarantine /Applications/DiskDoctor.app
   ```

### Build from source

This requires Xcode 15 or later.

```bash
git clone https://github.com/swaraadam/DiskDoctor.git
cd DiskDoctor
bash install.sh
```

`install.sh` builds the app with `scripts/build.sh`, installs it to `/Applications` and launches it. To build without installing, run `scripts/build.sh`; the app is written to `build/DiskDoctor.app`.

## Permissions

macOS protects some folders (Desktop, Documents, Downloads and other apps' data). On first launch you'll be asked to allow access. For complete numbers, grant Full Disk Access once from **⚙︎ → Grant Full Disk Access…**. Anything Disk Doctor can't read is counted under *System & other*.

## Project layout

```
Sources/DiskDoctor.swift      the whole app (models, scanner, SwiftUI views)
scripts/build.sh              compiles with swiftc and packages the .app bundle
install.sh                    build + install + launch
.github/workflows/release.yml builds a universal .app and publishes a release for each v* tag
```

The app avoids SwiftUI macros (`@State`, `@Observable`, `#Preview`) so it compiles with plain `swiftc`, without an Xcode project. Please keep it that way in contributions.

## Contributing

Issues and pull requests are welcome, especially:

- New cleanup targets. Include the path, why it's safe, and whether it should be *Safe* or *Review*.
- Human-readable names for cache folders (`Names.known` in the source).
- UI polish and accessibility.

Before you open a pull request:

1. Run `scripts/build.sh` and test the app on your Mac.
2. Never add anything that deletes user-created content without the *Review* label and moving it to the Trash.
3. Add a line to `CHANGELOG.md`.

## Releasing

1. Update `VERSION` and `CHANGELOG.md`.
2. Commit, then tag and push:

   ```bash
   git tag v1.1.0
   git push origin main v1.1.0
   ```

GitHub Actions builds a universal app and publishes the release, using that version's section from the changelog as the release notes.

## Roadmap

- Full app window for deeper analysis
- Low-storage and abnormal-growth notifications
- Docker Desktop cleanup
- Duplicate file detection
- App uninstaller
- App icon, Developer ID signing and notarization

## License

[MIT](LICENSE)
