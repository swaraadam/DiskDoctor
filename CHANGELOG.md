# Changelog

All notable changes to Disk Doctor are documented here. Versions follow [Semantic Versioning](https://semver.org).

## [1.0.0] - 2026-12-05

First public release.

### Added
- Menu bar app showing available space, with a status-aware icon (normal, low, critical). Display can be set to available space, percentage used, or icon only.
- **Overview** tab: available storage, a status label, a segmented storage bar, space that is safe to clean, space recovered so far, a daily storage trend with growth detection, and a clickable storage breakdown.
- **Explore** tab: browse folders sorted by size, find files over 200 MB, and reveal anything in Finder.
- **Cleanup** tab: items shown with readable app names and icons, labelled *Safe to clean* or *Review*, with a reason, location and last-changed date. Only safe items are preselected.
- Confirmation step that separates permanent deletion from moving to Trash, and reports the space actually recovered.
- Developer cleanup: Xcode (DerivedData, Archives, device support, documentation), simulators, CocoaPods, npm, pnpm, Yarn, Gradle, Android, Unity, Podman, old VS Code extension versions, and `node_modules` and Unity `Library` folders in inactive projects.
- Protected locations that are never offered for cleanup: iCloud and sync state, `~/.claude`, project source files, and Telegram data.
- Storage numbers from macOS volume APIs, matching Finder (including purgeable space).
- Launch-at-login toggle and a shortcut to the Full Disk Access settings.
