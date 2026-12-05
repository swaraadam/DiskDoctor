// Disk Doctor — lightweight storage intelligence for the macOS menu bar.
// Build with install.sh (compiles with swiftc, no Xcode project needed).
// Note: avoids SwiftUI macros (@State, @Observable, #Preview) so it compiles with plain swiftc.

import SwiftUI
import AppKit
import ServiceManagement

// MARK: - Theme

enum Theme {
    static let accent  = Color(red: 0.337, green: 0.549, blue: 0.957)   // #568CF4
    static let success = Color(red: 0.212, green: 0.749, blue: 0.627)   // #36BFA0
    static let warning = Color(red: 0.902, green: 0.678, blue: 0.325)   // #E6AD53
    static let danger  = Color(red: 0.937, green: 0.392, blue: 0.392)   // #EF6464
    static let violet  = Color(red: 0.616, green: 0.553, blue: 0.945)
    static let pink    = Color(red: 0.925, green: 0.482, blue: 0.639)
    static let teal    = Color(red: 0.322, green: 0.737, blue: 0.851)
    static let neutral = Color.gray.opacity(0.55)
    static let surface = Color.primary.opacity(0.055)
    static let hairline = Color.primary.opacity(0.08)
}

// MARK: - Formatting

enum Bytes {
    static func string(_ b: Int64) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: max(0, b))
    }

    static func parts(_ b: Int64) -> (number: String, unit: String) {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.includesUnit = false
        let n = f.string(fromByteCount: max(0, b))
        f.includesUnit = true
        f.includesCount = false
        let u = f.string(fromByteCount: max(0, b))
        return (n, u)
    }

    static func signed(_ b: Int64) -> String {
        (b >= 0 ? "+" : "−") + string(abs(b))
    }
}

let relativeFormatter: RelativeDateTimeFormatter = {
    let f = RelativeDateTimeFormatter()
    f.unitsStyle = .short
    return f
}()

func relative(_ d: Date) -> String {
    relativeFormatter.localizedString(for: d, relativeTo: Date())
}

// MARK: - Shell & file system helpers

enum Shell {
    @discardableResult
    static func run(_ command: String) -> String {
        let p = Process()
        let pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/bash")
        p.arguments = ["-c", command]
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()   // read before wait (avoids pipe deadlock)
        p.waitUntilExit()
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func quote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}

enum FS {
    static let home = NSHomeDirectory()
    static let fm = FileManager.default

    static func h(_ rel: String) -> String { (home as NSString).appendingPathComponent(rel) }
    static func exists(_ p: String) -> Bool { fm.fileExists(atPath: p) }
    static func name(_ p: String) -> String { (p as NSString).lastPathComponent }
    static func parent(_ p: String) -> String { (p as NSString).deletingLastPathComponent }

    static func isDir(_ p: String) -> Bool {
        var d: ObjCBool = false
        return fm.fileExists(atPath: p, isDirectory: &d) && d.boolValue
    }

    static func children(_ p: String) -> [String] {
        ((try? fm.contentsOfDirectory(atPath: p)) ?? []).map { (p as NSString).appendingPathComponent($0) }
    }

    /// Allocated size on disk (du), works for files and folders.
    static func size(_ p: String) -> Int64 {
        guard exists(p) else { return 0 }
        let out = Shell.run("du -sk \(Shell.quote(p)) 2>/dev/null | tail -1 | cut -f1")
        return (Int64(out.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0) * 1024
    }

    static func fileSize(_ p: String) -> Int64 {
        ((try? fm.attributesOfItem(atPath: p))?[.size] as? NSNumber)?.int64Value ?? 0
    }

    static func modified(_ p: String) -> Date? {
        (try? fm.attributesOfItem(atPath: p))?[.modificationDate] as? Date
    }

    static func pretty(_ p: String) -> String {
        p.hasPrefix(home) ? "~" + String(p.dropFirst(home.count)) : p
    }

    static func daysSince(_ d: Date) -> Int {
        max(0, Int(Date().timeIntervalSince(d) / 86400))
    }
}

enum Icons {
    static var cache: [String: NSImage] = [:]
    static func image(_ path: String) -> NSImage {
        if let i = cache[path] { return i }
        let i = NSWorkspace.shared.icon(forFile: path)
        i.size = NSSize(width: 32, height: 32)
        cache[path] = i
        return i
    }
}

// MARK: - Human-readable names for cache folders

enum Names {
    static let known: [String: String] = [
        "Google": "Google Chrome",
        "com.google.Chrome": "Google Chrome",
        "com.microsoft.VSCode": "Visual Studio Code",
        "com.microsoft.VSCode.ShipIt": "VS Code updates",
        "ms-playwright": "Playwright browsers",
        "ms-playwright-go": "Playwright browsers (Go)",
        "Homebrew": "Homebrew downloads",
        "CocoaPods": "CocoaPods",
        "UnityHub": "Unity Hub",
        "unityhub-updater": "Unity Hub updates",
        "com.unity3d.unityhub.ShipIt": "Unity Hub updates",
        "com.unity3d.UnityEditor": "Unity Editor",
        "Unity": "Unity",
        "us.zoom.xos": "Zoom",
        "node-gyp": "node-gyp headers",
        "go-build": "Go build cache",
        "gopls": "Go language server",
        "pip": "pip (Python)",
        "typescript": "TypeScript",
        "Yarn": "Yarn",
        "vscode-cpptools": "VS Code C/C++ tools",
        "claude-cli-nodejs": "Claude Code CLI",
        "com.anthropic.claudefordesktop.ShipIt": "Claude updates",
        "com.google.antigravity.ShipIt": "Antigravity updates",
        "GeoServices": "Maps tiles",
        "SiriTTS": "Siri voices",
        "Steam": "Steam",
        "Microsoft Edge": "Microsoft Edge",
        "ccache": "ccache (C/C++)",
        "JetBrains": "JetBrains IDEs",
        "Cypress": "Cypress",
        "org.swift.swiftpm": "Swift Package Manager",
        "com.apple.dt.Xcode": "Xcode",
        // ~/.cache
        "uv": "uv (Python)",
        "huggingface": "Hugging Face models",
        "whisper": "Whisper models",
        "faster-whisper-converted": "Whisper models (converted)",
        "torch": "PyTorch models",
        "nix": "Nix",
        "defold": "Defold",
        "node": "Node.js",
        "pnpm": "pnpm",
        "puppeteer": "Puppeteer browsers",
        "gh": "GitHub CLI",
        "nvim": "Neovim",
        "tree-sitter": "Tree-sitter",
        "cycles": "Blender Cycles kernels",
    ]

    static func resolve(_ folder: String) -> (name: String, icon: String?) {
        var name = known[folder]
        var icon: String? = nil
        let bundleID = folder.replacingOccurrences(of: ".ShipIt", with: "")
        if bundleID.contains("."), let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            icon = url.path
            if name == nil {
                name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
            }
        }
        if icon == nil, let n = name {
            for c in ["/Applications/\(n).app", "/System/Applications/\(n).app"] where FS.exists(c) {
                icon = c
                break
            }
        }
        if name == nil && folder.hasPrefix("com.apple.") {
            name = "macOS · " + (folder.components(separatedBy: ".").last ?? folder)
        }
        if folder.hasSuffix(".ShipIt"), let n = name, !n.lowercased().contains("update") {
            name = n + " updates"
        }
        return (name ?? folder, icon)
    }
}

// MARK: - Models

struct VolumeInfo {
    var name = "Macintosh HD"
    var total: Int64 = 0
    var available: Int64 = 0     // what Finder shows (includes purgeable)
    var strictFree: Int64 = 0    // immediately free blocks

    var occupied: Int64 { max(0, total - available) }
    var purgeable: Int64 { max(0, available - strictFree) }
    var freeFraction: Double { total > 0 ? Double(available) / Double(total) : 0 }

    static func read() -> VolumeInfo {
        var v = VolumeInfo()
        let keys: Set<URLResourceKey> = [
            .volumeNameKey, .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        ]
        if let r = try? URL(fileURLWithPath: "/").resourceValues(forKeys: keys) {
            v.name = r.volumeName ?? "Macintosh HD"
            v.total = Int64(r.volumeTotalCapacity ?? 0)
            v.strictFree = Int64(r.volumeAvailableCapacity ?? 0)
            v.available = r.volumeAvailableCapacityForImportantUsage ?? v.strictFree
        }
        if v.available == 0 { v.available = v.strictFree }
        return v
    }
}

enum StorageStatus {
    case normal, low, critical

    init(_ v: VolumeInfo) {
        if v.total == 0 { self = .normal; return }
        let gb = Double(v.available) / 1_000_000_000
        if gb < 8 || v.freeFraction < 0.04 { self = .critical }
        else if gb < 30 || v.freeFraction < 0.12 { self = .low }
        else { self = .normal }
    }

    var label: String {
        switch self {
        case .normal: return "Healthy"
        case .low: return "Low storage"
        case .critical: return "Critical"
        }
    }

    var color: Color {
        switch self {
        case .normal: return Theme.success
        case .low: return Theme.warning
        case .critical: return Theme.danger
        }
    }

    var symbol: String {
        switch self {
        case .normal: return "checkmark.circle.fill"
        case .low: return "exclamationmark.circle.fill"
        case .critical: return "exclamationmark.triangle.fill"
        }
    }
}

struct StorageCategory: Identifiable {
    let id: String
    let name: String
    let bytes: Int64
    let path: String?
    let hiddenOnly: Bool

    var color: Color { StorageCategory.color(for: id) }
    var symbol: String { StorageCategory.symbol(for: id) }

    static func color(for id: String) -> Color {
        switch id {
        case "apps": return Theme.accent
        case "library": return Theme.violet
        case "hidden": return Theme.pink
        case "downloads": return Theme.success
        case "documents", "desktop": return Theme.warning
        case "media": return Theme.teal
        case "trash": return Theme.danger
        default: return Theme.neutral
        }
    }

    static func symbol(for id: String) -> String {
        switch id {
        case "apps": return "square.grid.2x2"
        case "library": return "books.vertical"
        case "hidden": return "eye.slash"
        case "downloads": return "arrow.down.circle"
        case "documents": return "doc.text"
        case "desktop": return "menubar.dock.rectangle"
        case "media": return "photo.on.rectangle"
        case "trash": return "trash"
        default: return "gearshape.2"
        }
    }
}

struct Snapshot: Codable {
    var date: Date
    var available: Int64
    var categories: [String: Int64]
}

struct Growth: Identifiable {
    let id: String
    let name: String
    let delta: Int64
}

enum Safety {
    case safe, review
    var label: String { self == .safe ? "Safe to clean" : "Review" }
    var color: Color { self == .safe ? Theme.success : Theme.warning }
}

enum CleanGroup: Int, CaseIterable {
    case apps, developer, projects, logs, downloads, messaging

    var title: String {
        switch self {
        case .apps: return "Application caches"
        case .developer: return "Developer"
        case .projects: return "Inactive projects"
        case .logs: return "Logs"
        case .downloads: return "Downloads & Trash"
        case .messaging: return "Messaging apps"
        }
    }

    var symbol: String {
        switch self {
        case .apps: return "square.stack.3d.up"
        case .developer: return "hammer"
        case .projects: return "shippingbox"
        case .logs: return "doc.plaintext"
        case .downloads: return "arrow.down.circle"
        case .messaging: return "bubble.left.and.bubble.right"
        }
    }
}

struct CleanItem: Identifiable {
    let id: String
    let name: String
    let reason: String
    let paths: [String]
    let bytes: Int64
    let safety: Safety
    let group: CleanGroup
    let toTrash: Bool
    let modified: Date?
    let iconPath: String?
    var selected: Bool

    var subtitle: String {
        let loc = paths.count == 1 ? FS.pretty(paths[0]) : "\(paths.count) items"
        let action = toTrash ? "moves to Trash" : "deletes permanently"
        var s = "\(loc) · \(action)"
        if let m = modified { s += " · changed \(relative(m))" }
        return s
    }
}

struct ExploreLocation: Equatable {
    let path: String
    let title: String
    let hiddenOnly: Bool
}

struct ExploreEntry: Identifiable {
    var id: String { path }
    let path: String
    let name: String
    let bytes: Int64
    let isDir: Bool
}

struct CleanResult {
    let recovered: Int64
    let trashed: Int64
    let failed: [String]

    var summary: String {
        var s = "Recovered \(Bytes.string(recovered))"
        if trashed > 0 { s += " · \(Bytes.string(trashed)) in Trash" }
        if !failed.isEmpty { s += " · \(failed.count) failed" }
        return s
    }
}

// MARK: - Scanner

enum Scanner {

    // Storage breakdown -------------------------------------------------------

    static func breakdown(volume: VolumeInfo) -> [StorageCategory] {
        let home = FS.home
        var cats: [StorageCategory] = []

        let apps = FS.size("/Applications") + FS.size(FS.h("Applications"))
        cats.append(StorageCategory(id: "apps", name: "Applications", bytes: apps, path: "/Applications", hiddenOnly: false))

        cats.append(StorageCategory(id: "library", name: "Library", bytes: FS.size(FS.h("Library")), path: FS.h("Library"), hiddenOnly: false))

        var hidden: Int64 = 0
        for p in FS.children(home) where FS.name(p).hasPrefix(".") && FS.name(p) != ".Trash" && FS.isDir(p) {
            hidden += FS.size(p)
        }
        cats.append(StorageCategory(id: "hidden", name: "Hidden files", bytes: hidden, path: home, hiddenOnly: true))

        cats.append(StorageCategory(id: "downloads", name: "Downloads", bytes: FS.size(FS.h("Downloads")), path: FS.h("Downloads"), hiddenOnly: false))
        cats.append(StorageCategory(id: "documents", name: "Documents", bytes: FS.size(FS.h("Documents")), path: FS.h("Documents"), hiddenOnly: false))
        cats.append(StorageCategory(id: "desktop", name: "Desktop", bytes: FS.size(FS.h("Desktop")), path: FS.h("Desktop"), hiddenOnly: false))

        let media = FS.size(FS.h("Movies")) + FS.size(FS.h("Music")) + FS.size(FS.h("Pictures"))
        cats.append(StorageCategory(id: "media", name: "Movies, Music & Photos", bytes: media, path: home, hiddenOnly: false))

        let trash = FS.size(FS.h(".Trash"))
        if trash > 50_000_000 {
            cats.append(StorageCategory(id: "trash", name: "Trash", bytes: trash, path: FS.h(".Trash"), hiddenOnly: false))
        }

        let known = cats.filter { $0.bytes > 0 }.sorted { $0.bytes > $1.bytes }
        let accounted = known.reduce(Int64(0)) { $0 + $1.bytes }
        let other = StorageCategory(id: "other", name: "System & other", bytes: max(0, volume.occupied - accounted), path: nil, hiddenOnly: false)
        return known + [other]
    }

    // Explore -----------------------------------------------------------------

    static func list(_ loc: ExploreLocation) -> [ExploreEntry] {
        if loc.hiddenOnly {
            return FS.children(loc.path)
                .filter { FS.name($0).hasPrefix(".") && FS.name($0) != ".Trash" && FS.name($0) != ".DS_Store" }
                .map { ExploreEntry(path: $0, name: FS.name($0), bytes: FS.size($0), isDir: FS.isDir($0)) }
                .filter { $0.bytes > 0 }
                .sorted { $0.bytes > $1.bytes }
        }
        let out = Shell.run("du -a -k -d 1 \(Shell.quote(loc.path)) 2>/dev/null")
        var result: [ExploreEntry] = []
        for line in out.split(separator: "\n") {
            let parts = line.split(separator: "\t", maxSplits: 1)
            guard parts.count == 2, let kb = Int64(parts[0].trimmingCharacters(in: .whitespaces)) else { continue }
            let p = String(parts[1])
            if p == loc.path || p == loc.path + "/" { continue }
            let n = FS.name(p)
            if n == ".DS_Store" || kb == 0 { continue }
            result.append(ExploreEntry(path: p, name: n, bytes: kb * 1024, isDir: FS.isDir(p)))
        }
        return result.sorted { $0.bytes > $1.bytes }
    }

    static func largestFiles(under path: String) -> [ExploreEntry] {
        let out = Shell.run("find \(Shell.quote(path)) -xdev -type f -size +200M 2>/dev/null | head -300")
        var result: [ExploreEntry] = []
        for line in out.split(separator: "\n") {
            let p = String(line)
            result.append(ExploreEntry(path: p, name: FS.name(p), bytes: FS.fileSize(p), isDir: false))
        }
        return Array(result.sorted { $0.bytes > $1.bytes }.prefix(60))
    }

    // Cleanup candidates --------------------------------------------------------

    static let devCacheFolders: Set<String> = [
        "Homebrew", "CocoaPods", "ms-playwright", "ms-playwright-go", "node-gyp", "go-build", "gopls",
        "pip", "typescript", "Yarn", "pnpm", "ccache", "JetBrains", "Unity", "UnityHub",
        "com.unity3d.UnityEditor", "unityhub-updater", "com.unity3d.unityhub.ShipIt", "vscode-cpptools",
        "claude-cli-nodejs", "Cypress", "org.swift.swiftpm", "com.apple.dt.Xcode",
    ]

    /// Never offered for cleanup (iCloud, keychain-adjacent and sync state).
    static let protectedCacheFolders: Set<String> = [
        "com.apple.bird", "CloudKit", "com.apple.cloudd", "com.apple.nsurlsessiond", "FamilyCircle",
        "com.apple.containermanagerd", "com.apple.akd", "com.apple.Safari.SafeBrowsing",
        "com.apple.homed", "com.apple.findmy.fmipcore",
    ]

    static let modelCacheFolders: Set<String> = [
        "huggingface", "whisper", "faster-whisper-converted", "torch", "lm-studio", "ollama",
    ]

    static func cleanupCandidates() -> [CleanItem] {
        var items: [CleanItem] = []

        func add(_ id: String, _ name: String, _ reason: String, _ paths: [String], _ safety: Safety,
                 _ group: CleanGroup, toTrash: Bool = false, minBytes: Int64 = 10_000_000, icon: String? = nil) {
            if items.contains(where: { $0.id == id }) { return }
            let existing = paths.filter { FS.exists($0) }
            guard !existing.isEmpty else { return }
            let bytes = existing.reduce(Int64(0)) { $0 + FS.size($1) }
            guard bytes >= minBytes else { return }
            let mod = existing.compactMap { FS.modified($0) }.max()
            items.append(CleanItem(id: id, name: name, reason: reason, paths: existing, bytes: bytes,
                                   safety: safety, group: group, toTrash: toTrash, modified: mod,
                                   iconPath: icon, selected: safety == .safe))
        }

        // ~/Library/Caches
        for p in FS.children(FS.h("Library/Caches")) where FS.isDir(p) {
            let folder = FS.name(p)
            if protectedCacheFolders.contains(folder) { continue }
            let resolved = Names.resolve(folder)
            let isDev = devCacheFolders.contains(folder)
            let isApple = folder.hasPrefix("com.apple.") && !isDev
            let reason: String
            if isDev { reason = "Download/build cache — re-created automatically when needed" }
            else if isApple { reason = "macOS system cache — usually safe, rebuilt by macOS" }
            else { reason = "App cache — the app rebuilds it as needed" }
            add("cache:\(folder)", resolved.name, reason, [p], isApple ? .review : .safe,
                isDev ? .developer : .apps, icon: resolved.icon)
        }

        // ~/.cache
        for p in FS.children(FS.h(".cache")) where FS.isDir(p) {
            let folder = FS.name(p)
            if folder == "claude" { continue }
            let isModel = modelCacheFolders.contains(folder)
            add("dotcache:\(folder)", Names.resolve(folder).name,
                isModel ? "Downloaded AI models — large to re-download" : "Tool cache — re-created automatically",
                [p], isModel ? .review : .safe, .developer)
        }

        // Logs
        for p in FS.children(FS.h("Library/Logs")) where FS.isDir(p) {
            let folder = FS.name(p)
            add("log:\(folder)", "\(Names.resolve(folder).name) logs", "Diagnostic logs — safe to remove",
                [p], .safe, .logs, minBytes: 5_000_000)
        }

        // Developer tools
        add("xcode:derived", "Xcode DerivedData", "Build intermediates — Xcode rebuilds them on next build",
            [FS.h("Library/Developer/Xcode/DerivedData")], .safe, .developer)
        add("xcode:docs", "Xcode documentation cache", "Re-downloaded when you open documentation",
            [FS.h("Library/Developer/Xcode/DocumentationCache")], .safe, .developer)
        add("xcode:archives", "Xcode Archives", "Archived app builds — keep any you still need to ship or symbolicate",
            [FS.h("Library/Developer/Xcode/Archives")], .review, .developer, toTrash: true)
        add("xcode:devicesupport", "Device support files", "Re-created when you next connect a device",
            [FS.h("Library/Developer/Xcode/iOS DeviceSupport"),
             FS.h("Library/Developer/Xcode/watchOS DeviceSupport"),
             FS.h("Library/Developer/Xcode/tvOS DeviceSupport")], .review, .developer)
        add("sim:caches", "Simulator caches", "Re-created automatically by the Simulator",
            [FS.h("Library/Developer/CoreSimulator/Caches")], .safe, .developer)
        add("sim:ncsr", "Simulator runtime data", "Re-created the next time the simulator runs",
            [FS.h("Library/Developer/NCSRSimSet")], .review, .developer)
        add("pods", "CocoaPods spec repos", "Re-downloaded on the next pod install",
            [FS.h(".cocoapods/repos")], .safe, .developer)
        add("npm", "npm cache", "Packages re-download when needed",
            [FS.h(".npm/_cacache")], .safe, .developer)
        add("pnpm", "pnpm store", "Packages re-download on the next install",
            [FS.h("Library/pnpm/store"), FS.h(".local/share/pnpm/store")], .safe, .developer)
        add("yarn", "Yarn cache", "Packages re-download when needed",
            [FS.h(".yarn/berry/cache")], .safe, .developer)
        add("gradle", "Gradle caches", "Android/Gradle dependencies — re-downloaded on next build",
            [FS.h(".gradle/caches"), FS.h(".gradle/wrapper/dists")], .safe, .developer)
        add("android:cache", "Android build cache", "Re-created automatically",
            [FS.h(".android/cache")], .safe, .developer)
        add("android:avd", "Android emulators", "Virtual devices — you'll need to recreate them in Android Studio",
            [FS.h(".android/avd")], .review, .developer)
        add("unity:cache", "Unity package cache", "Re-downloaded by Unity when needed",
            [FS.h("Library/Unity/cache")], .safe, .developer)
        add("containers", "Podman containers & images", "Removes all local containers, images and volumes",
            [FS.h(".local/share/containers")], .review, .developer)

        let oldExt = oldVSCodeExtensions()
        if !oldExt.isEmpty {
            add("vscode:old", "Old VS Code extension versions (\(oldExt.count))",
                "Superseded by newer installed versions", oldExt, .safe, .developer)
        }

        // Inactive projects (node_modules, Unity Library folders)
        for root in projectRoots() {
            let nm = Shell.run("find \(Shell.quote(root)) -maxdepth 5 -type d -name node_modules -prune 2>/dev/null")
            for line in nm.split(separator: "\n") {
                let path = String(line)
                let project = FS.parent(path)
                let days = FS.daysSince(lastActivity(project))
                guard days >= 30 else { continue }
                add("nm:\(path)", "node_modules · \(FS.name(project))",
                    "Project untouched for \(days) days — run npm install to restore", [path],
                    .review, .projects, minBytes: 50_000_000)
            }
            let unity = Shell.run("find \(Shell.quote(root)) -maxdepth 4 -type d -name ProjectSettings -not -path '*/node_modules/*' 2>/dev/null")
            for line in unity.split(separator: "\n") {
                let project = FS.parent(String(line))
                let lib = (project as NSString).appendingPathComponent("Library")
                guard FS.isDir(lib), FS.isDir((project as NSString).appendingPathComponent("Assets")) else { continue }
                if FS.exists((project as NSString).appendingPathComponent("Temp")) { continue }   // project is open
                let days = FS.daysSince(lastActivity(project))
                guard days >= 21 else { continue }
                add("unitylib:\(project)", "Unity Library · \(FS.name(project))",
                    "Untouched for \(days) days — Unity regenerates it on next open (first open is slow)",
                    [lib], .review, .projects, minBytes: 200_000_000)
            }
        }

        // Downloads
        let dl = FS.h("Downloads")
        let dlFiles = FS.children(dl).filter { !FS.isDir($0) }
        let buildZips = dlFiles.filter { FS.name($0).hasPrefix("build-") && FS.name($0).hasSuffix(".zip") }
        add("dl:builds", "Game build zips (\(buildZips.count))", "Exported builds in Downloads — check none are still needed",
            buildZips, .review, .downloads, toTrash: true)
        let installers = dlFiles.filter { ["dmg", "pkg", "xip"].contains(($0 as NSString).pathExtension.lowercased()) }
        add("dl:installers", "Installers (\(installers.count))", "Disk images and installers you've probably already installed",
            installers, .review, .downloads, toTrash: true)
        let grouped = Set(buildZips + installers)
        for f in dlFiles where !grouped.contains(f) {
            guard FS.fileSize(f) >= 100_000_000, let m = FS.modified(f) else { continue }
            let days = FS.daysSince(m)
            guard days >= 60 else { continue }
            add("dl:\(f)", FS.name(f), "Large download, not changed in \(days) days", [f],
                .review, .downloads, toTrash: true, minBytes: 100_000_000)
        }

        add("trash", "Empty Trash", "Files you've already deleted", [FS.h(".Trash")], .review, .downloads)

        // Messaging
        add("whatsapp", "WhatsApp downloaded media", "Photos and videos saved from chats — they stay on your phone",
            [FS.h("Library/Group Containers/group.net.whatsapp.WhatsApp.shared/Message/Media")],
            .review, .messaging, toTrash: true)

        return items.sorted { $0.bytes > $1.bytes }
    }

    static func oldVSCodeExtensions() -> [String] {
        var groups: [String: [String]] = [:]
        for p in FS.children(FS.h(".vscode/extensions")) where FS.isDir(p) {
            let n = FS.name(p)
            guard let r = n.range(of: #"-\d+\.\d+"#, options: .regularExpression) else { continue }
            groups[String(n[..<r.lowerBound]), default: []].append(p)
        }
        var old: [String] = []
        for (_, paths) in groups where paths.count > 1 {
            let sorted = paths.sorted { FS.name($0).compare(FS.name($1), options: .numeric) == .orderedAscending }
            old.append(contentsOf: sorted.dropLast())
        }
        return old
    }

    static func projectRoots() -> [String] {
        let names = ["Developer", "Documents", "Desktop", "Projects", "Code", "dev", "src", "work",
                     "Unity", "GitHub", "repos", "Sites"]
        var seen = Set<String>()
        var out: [String] = []
        for n in names {
            let p = FS.h(n)
            let key = p.lowercased()
            if FS.isDir(p) && !seen.contains(key) {
                seen.insert(key)
                out.append(p)
            }
        }
        return out
    }

    static func lastActivity(_ project: String) -> Date {
        let candidates = [project, project + "/.git/index", project + "/.git/HEAD", project + "/package.json",
                          project + "/Assets", project + "/ProjectSettings/ProjectSettings.asset"]
        return candidates.compactMap { FS.modified($0) }.max() ?? .distantPast
    }
}

// MARK: - App model

final class DiskModel: ObservableObject {
    // Storage
    @Published var volume = VolumeInfo()
    @Published var categories: [StorageCategory] = []
    @Published var isScanningBreakdown = false
    @Published var lastScan: Date? = nil
    @Published var history: [Snapshot] = []

    // Cleanup
    @Published var items: [CleanItem] = []
    @Published var isScanningCleanup = false
    @Published var isCleaning = false
    @Published var confirming = false
    @Published var lastResult: CleanResult? = nil
    @Published var totalRecovered: Int64 = 0

    // Explore
    @Published var exploreStack: [ExploreLocation] = []
    @Published var exploreEntries: [ExploreEntry] = []
    @Published var isExploring = false
    @Published var exploreMode: Int = 0      // 0 = folders, 1 = largest files

    // UI / settings
    @Published var tab: Int = 0
    @Published var menuBarStyle: Int = 0 {
        didSet { UserDefaults.standard.set(menuBarStyle, forKey: "menuBarStyle") }
    }
    @Published var launchAtLogin = false

    private var timer: Timer?
    private var exploreToken = UUID()

    init() {
        let d = UserDefaults.standard
        totalRecovered = Int64(d.integer(forKey: "totalRecovered"))
        menuBarStyle = d.integer(forKey: "menuBarStyle")
        launchAtLogin = SMAppService.mainApp.status == .enabled
        history = DiskModel.loadHistory()
        volume = VolumeInfo.read()
        fullScan()

        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    // MARK: Refresh

    func tick() {
        volume = VolumeInfo.read()
        if let last = lastScan, Date().timeIntervalSince(last) > 30 * 60 { fullScan() }
    }

    func fullScan() {
        guard !isScanningBreakdown else { return }
        isScanningBreakdown = true
        isScanningCleanup = true
        DispatchQueue.global(qos: .utility).async {
            let vol = VolumeInfo.read()
            let cats = Scanner.breakdown(volume: vol)
            DispatchQueue.main.async {
                self.volume = vol
                self.categories = cats
                self.isScanningBreakdown = false
                self.lastScan = Date()
                self.recordSnapshot()
            }
            let found = Scanner.cleanupCandidates()
            DispatchQueue.main.async { self.applyCleanupResults(found) }
        }
    }

    func rescanCleanup() {
        guard !isScanningCleanup else { return }
        isScanningCleanup = true
        DispatchQueue.global(qos: .utility).async {
            let found = Scanner.cleanupCandidates()
            DispatchQueue.main.async { self.applyCleanupResults(found) }
        }
    }

    private func applyCleanupResults(_ found: [CleanItem]) {
        var previous: [String: Bool] = [:]
        for i in items { previous[i.id] = i.selected }
        items = found.map { item in
            var copy = item
            if let sel = previous[item.id] { copy.selected = sel }
            return copy
        }
        isScanningCleanup = false
    }

    // MARK: History

    static func loadHistory() -> [Snapshot] {
        guard let data = UserDefaults.standard.data(forKey: "history"),
              let h = try? JSONDecoder().decode([Snapshot].self, from: data) else { return [] }
        return h
    }

    private func recordSnapshot() {
        var cats: [String: Int64] = [:]
        for c in categories { cats[c.id] = c.bytes }
        let snap = Snapshot(date: Date(), available: volume.available, categories: cats)
        if let last = history.last, Calendar.current.isDate(last.date, inSameDayAs: snap.date) {
            history[history.count - 1] = snap
        } else {
            history.append(snap)
        }
        if history.count > 60 { history.removeFirst(history.count - 60) }
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: "history")
        }
    }

    var trendBaseline: Snapshot? {
        guard history.count >= 2 else { return nil }
        let target = Date().addingTimeInterval(-7 * 86400)
        return history.last(where: { $0.date <= target }) ?? history.first
    }

    var trendText: String? {
        guard let b = trendBaseline else { return nil }
        let delta = volume.available - b.available
        let days = max(1, FS.daysSince(b.date))
        let window = days >= 7 ? "this week" : "in \(days) day\(days == 1 ? "" : "s")"
        let arrow = delta < 0 ? "↓" : "↑"
        return "\(arrow) \(Bytes.string(abs(delta))) free \(window)"
    }

    var trendIsDown: Bool {
        guard let b = trendBaseline else { return false }
        return volume.available < b.available
    }

    var growth: [Growth] {
        guard let b = trendBaseline else { return [] }
        var out: [Growth] = []
        for c in categories where c.id != "other" {
            let old = b.categories[c.id] ?? c.bytes
            let d = c.bytes - old
            if d > 300_000_000 { out.append(Growth(id: c.id, name: c.name, delta: d)) }
        }
        return Array(out.sorted { $0.delta > $1.delta }.prefix(3))
    }

    // MARK: Cleanup selection

    var selected: [CleanItem] { items.filter { $0.selected } }
    var selectedCount: Int { selected.count }
    var selectedBytes: Int64 { selected.reduce(Int64(0)) { $0 + $1.bytes } }
    var allBytes: Int64 { items.reduce(Int64(0)) { $0 + $1.bytes } }
    var safeBytes: Int64 { items.filter { $0.safety == .safe }.reduce(Int64(0)) { $0 + $1.bytes } }
    var permanentSelected: [CleanItem] { selected.filter { !$0.toTrash } }
    var trashSelected: [CleanItem] { selected.filter { $0.toTrash } }
    var reviewSelectedCount: Int { selected.filter { $0.safety == .review }.count }
    var isDestructiveSelection: Bool { selected.contains { $0.safety == .review && !$0.toTrash } }

    var groupsPresent: [CleanGroup] {
        CleanGroup.allCases.filter { g in items.contains { $0.group == g } }
    }
    func itemsIn(_ g: CleanGroup) -> [CleanItem] { items.filter { $0.group == g } }
    func bytesIn(_ g: CleanGroup) -> Int64 { itemsIn(g).reduce(Int64(0)) { $0 + $1.bytes } }

    func toggle(_ id: String) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].selected.toggle()
        confirming = false
    }
    func selectSafe() { for i in items.indices { items[i].selected = items[i].safety == .safe }; confirming = false }
    func selectAll() { for i in items.indices { items[i].selected = true }; confirming = false }
    func selectNone() { for i in items.indices { items[i].selected = false }; confirming = false }

    // MARK: Cleanup

    func performCleanup() {
        let chosen = selected
        guard !chosen.isEmpty else { return }
        confirming = false
        isCleaning = true
        let before = VolumeInfo.read().strictFree

        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            var trashed: Int64 = 0
            var failed: [String] = []
            var done = Set<String>()

            for item in chosen {
                var ok = true
                for p in item.paths {
                    if item.id == "trash" {
                        for c in FS.children(p) {
                            try? fm.removeItem(atPath: c)
                            if FS.exists(c) { Shell.run("rm -rf \(Shell.quote(c)) 2>/dev/null") }
                        }
                    } else if item.toTrash {
                        do { try fm.trashItem(at: URL(fileURLWithPath: p), resultingItemURL: nil) }
                        catch { ok = false }
                    } else {
                        do { try fm.removeItem(atPath: p) }
                        catch {
                            Shell.run("rm -rf \(Shell.quote(p)) 2>/dev/null")
                            if FS.exists(p) { ok = false }
                        }
                    }
                }
                if ok {
                    done.insert(item.id)
                    if item.toTrash { trashed += item.bytes }
                } else {
                    failed.append(item.name)
                }
            }

            Thread.sleep(forTimeInterval: 1.0)   // let APFS settle before measuring
            let after = VolumeInfo.read().strictFree
            let recovered = max(0, after - before)

            DispatchQueue.main.async {
                self.items.removeAll { done.contains($0.id) }
                self.totalRecovered += recovered
                UserDefaults.standard.set(Int(self.totalRecovered), forKey: "totalRecovered")
                self.lastResult = CleanResult(recovered: recovered, trashed: trashed, failed: failed)
                self.isCleaning = false
                self.volume = VolumeInfo.read()
            }
        }
    }

    func resetRecovered() {
        totalRecovered = 0
        UserDefaults.standard.set(0, forKey: "totalRecovered")
    }

    // MARK: Explore

    var homeLocation: ExploreLocation { ExploreLocation(path: FS.home, title: "Home", hiddenOnly: false) }

    func selectTab(_ i: Int) {
        tab = i
        confirming = false
        if i == 1 && exploreStack.isEmpty { exploreHome() }
    }

    func exploreHome() {
        exploreStack = [homeLocation]
        loadExplore()
    }

    func openCategory(_ c: StorageCategory) {
        guard let p = c.path else { return }
        exploreMode = 0
        exploreStack = [ExploreLocation(path: p, title: c.name, hiddenOnly: c.hiddenOnly)]
        tab = 1
        loadExplore()
    }

    func exploreOpen(_ e: ExploreEntry) {
        guard e.isDir else { return }
        exploreMode = 0
        exploreStack.append(ExploreLocation(path: e.path, title: e.name, hiddenOnly: false))
        loadExplore()
    }

    var canGoBack: Bool {
        guard let cur = exploreStack.last else { return false }
        return exploreStack.count > 1 || cur.path != FS.home || cur.hiddenOnly
    }

    func exploreBack() {
        if exploreStack.count > 1 {
            exploreStack.removeLast()
        } else if let cur = exploreStack.last {
            let parent = FS.parent(cur.path)
            if cur.hiddenOnly || cur.path == FS.home || parent == "/" || !parent.hasPrefix(FS.home) {
                exploreStack = [homeLocation]
            } else {
                let title = parent == FS.home ? "Home" : FS.name(parent)
                exploreStack = [ExploreLocation(path: parent, title: title, hiddenOnly: false)]
            }
        }
        loadExplore()
    }

    func setExploreMode(_ m: Int) {
        exploreMode = m
        loadExplore()
    }

    func loadExplore() {
        guard let loc = exploreStack.last else { return }
        let mode = exploreMode
        let token = UUID()
        exploreToken = token
        isExploring = true
        exploreEntries = []
        DispatchQueue.global(qos: .userInitiated).async {
            let entries = mode == 1 ? Scanner.largestFiles(under: loc.path) : Scanner.list(loc)
            DispatchQueue.main.async {
                guard self.exploreToken == token else { return }
                self.exploreEntries = entries
                self.isExploring = false
            }
        }
    }

    // MARK: System

    func reveal(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {}
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func openFullDiskAccess() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    var menuBarText: String {
        guard volume.total > 0 else { return "…" }
        if menuBarStyle == 1 {
            return "\(Int(((1 - volume.freeFraction) * 100).rounded()))%"
        }
        return Bytes.string(volume.available)
    }
}

// MARK: - Shared components

struct Card<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surface))
    }
}

struct StatusPill: View {
    let status: StorageStatus
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: status.symbol).font(.system(size: 10, weight: .semibold))
            Text(status.label).font(.system(size: 11, weight: .medium))
        }
        .foregroundColor(status.color)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(status.color.opacity(0.14)))
    }
}

struct SafetyBadge: View {
    let safety: Safety
    var body: some View {
        Text(safety.label)
            .font(.system(size: 9, weight: .semibold))
            .foregroundColor(safety.color)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(Capsule().fill(safety.color.opacity(0.14)))
            .fixedSize()
    }
}

struct SizeBar: View {
    let fraction: Double
    var color: Color = Theme.accent
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.surface)
                Capsule().fill(color.opacity(0.8))
                    .frame(width: max(2, g.size.width * CGFloat(min(1, max(0, fraction)))))
            }
        }
    }
}

struct SegmentedBar: View {
    let categories: [StorageCategory]
    let total: Int64
    let occupied: Int64

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                if categories.isEmpty {
                    Rectangle().fill(Theme.neutral).frame(width: width(occupied, geo.size.width))
                } else {
                    ForEach(categories) { c in
                        Rectangle().fill(c.color).frame(width: width(c.bytes, geo.size.width))
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .background(Theme.surface)
            .clipShape(Capsule())
        }
    }

    func width(_ b: Int64, _ w: CGFloat) -> CGFloat {
        guard total > 0 else { return 0 }
        return max(0, w * CGFloat(Double(b) / Double(total)) - 2)
    }
}

struct Sparkline: Shape {
    let values: [Double]
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard values.count >= 2, let lo = values.min(), let hi = values.max() else { return p }
        let range = max(hi - lo, 1)
        for (i, v) in values.enumerated() {
            let x = rect.minX + rect.width * CGFloat(i) / CGFloat(values.count - 1)
            let y = rect.maxY - rect.height * CGFloat((v - lo) / range)
            if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
        }
        return p
    }
}

struct CenteredMessage: View {
    let text: String
    var spinner = false
    var body: some View {
        VStack(spacing: 8) {
            Spacer()
            if spinner { ProgressView().controlSize(.small) }
            Text(text)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }
}

// MARK: - Header, capacity, tabs, footer

struct HeaderView: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.surface)
                Image(systemName: "internaldrive").font(.system(size: 16, weight: .medium))
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text("Disk Doctor").font(.system(size: 14, weight: .semibold))
                Text(model.volume.name).font(.system(size: 11)).foregroundColor(.secondary)
            }
            Spacer()
            Button { model.fullScan() } label: {
                Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderless)
            .help("Rescan")
            .disabled(model.isScanningBreakdown)
            SettingsMenu(model: model)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
    }
}

struct SettingsMenu: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        Menu {
            Picker("Menu bar shows", selection: $model.menuBarStyle) {
                Text("Available space").tag(0)
                Text("Percentage used").tag(1)
                Text("Icon only").tag(2)
            }
            Toggle("Launch at login", isOn: Binding(get: { model.launchAtLogin },
                                                    set: { model.setLaunchAtLogin($0) }))
            Divider()
            Button("Grant Full Disk Access…") { model.openFullDiskAccess() }
            Button("Reset recovered total") { model.resetRecovered() }
            Divider()
            Button("Quit Disk Doctor") { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "gearshape").font(.system(size: 12, weight: .medium))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

struct CapacityView: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        let v = model.volume
        let parts = Bytes.parts(v.available)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Available storage").font(.system(size: 11)).foregroundColor(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(parts.number)
                            .font(.system(size: 34, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text(parts.unit)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    Text("of \(Bytes.string(v.total)) total capacity")
                        .font(.system(size: 11)).foregroundColor(.secondary)
                }
                Spacer()
                StatusPill(status: StorageStatus(v))
            }
            SegmentedBar(categories: model.categories, total: v.total, occupied: v.occupied)
                .frame(height: 8)
            HStack {
                Text("\(Bytes.string(v.occupied)) occupied")
                Spacer()
                Text(String(format: "%.1f%% available", v.freeFraction * 100))
            }
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            .monospacedDigit()
            if v.purgeable > 500_000_000 {
                Text("Includes \(Bytes.string(v.purgeable)) purgeable space macOS frees on demand")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
    }
}

struct TabBar: View {
    @ObservedObject var model: DiskModel
    let titles = ["Overview", "Explore", "Cleanup"]
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { i in
                Button { model.selectTab(i) } label: {
                    Text(titles[i])
                        .font(.system(size: 12, weight: model.tab == i ? .semibold : .regular))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(model.tab == i ? Theme.surface : Color.clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundColor(model.tab == i ? .primary : .secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }
}

struct FooterView: View {
    @ObservedObject var model: DiskModel

    var busy: Bool { model.isScanningBreakdown || model.isScanningCleanup || model.isCleaning }

    var statusText: String {
        if model.isCleaning { return "Cleaning…" }
        if busy { return "Scanning…" }
        if let last = model.lastScan { return "Scan complete · \(relative(last))" }
        return "Ready"
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(busy ? Theme.warning : Theme.success).frame(width: 6, height: 6)
            Text(statusText).font(.system(size: 11)).foregroundColor(.secondary)
            Spacer()
            Button { model.reveal(FS.home) } label: {
                HStack(spacing: 3) {
                    Text("Open in Finder")
                    Image(systemName: "arrow.up.right").font(.system(size: 9, weight: .semibold))
                }
            }
            .buttonStyle(.borderless)
            .font(.system(size: 11))
            .foregroundColor(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Rectangle().fill(Theme.hairline).frame(height: 1) }
    }
}

// MARK: - Overview tab

struct OverviewTab: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                CleanupSummaryCard(model: model)
                TrendCard(model: model)
                BreakdownList(model: model)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }
}

struct CleanupSummaryCard: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                if let r = model.lastResult {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles").foregroundColor(Theme.success)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(Bytes.string(r.recovered)) recovered")
                                .font(.system(size: 13, weight: .semibold))
                            Text(r.trashed > 0 ? "\(Bytes.string(r.trashed)) moved to Trash" : "Successfully cleaned")
                                .font(.system(size: 11)).foregroundColor(.secondary)
                        }
                        Spacer()
                        Image(systemName: "checkmark.circle").foregroundColor(Theme.success)
                    }
                    Divider()
                }
                HStack {
                    Text("Safe to clean now").font(.system(size: 12)).foregroundColor(.secondary)
                    Spacer()
                    if model.isScanningCleanup && model.items.isEmpty {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(Bytes.string(model.safeBytes))
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                    }
                }
                Button { model.selectTab(2) } label: {
                    HStack(spacing: 4) {
                        Spacer()
                        Text("Review cleanup")
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        Spacer()
                    }
                    .font(.system(size: 12, weight: .medium))
                    .padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.surface))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if model.totalRecovered > 0 {
                    Text("\(Bytes.string(model.totalRecovered)) recovered with Disk Doctor so far")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}

struct TrendCard: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Storage trend").font(.system(size: 13, weight: .semibold))
                    Spacer()
                    if let t = model.trendText {
                        Text(t)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(model.trendIsDown ? Theme.warning : Theme.success)
                    }
                }
                if model.history.count >= 2 {
                    Sparkline(values: model.history.suffix(14).map { Double($0.available) })
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                        .frame(height: 34)
                    ForEach(model.growth) { g in
                        HStack(spacing: 8) {
                            Circle().fill(StorageCategory.color(for: g.id)).frame(width: 6, height: 6)
                            Text(g.name).font(.system(size: 12))
                            Spacer()
                            Text(Bytes.signed(g.delta))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(Theme.warning)
                                .monospacedDigit()
                        }
                    }
                } else {
                    Text("Disk Doctor records a snapshot each day. Come back tomorrow to see which folders are growing.")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct BreakdownList: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Storage breakdown").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button("Explore all") {
                    model.exploreMode = 0
                    model.tab = 1
                    model.exploreHome()
                }
                .buttonStyle(.plain)
                .font(.system(size: 12))
                .foregroundColor(Theme.accent)
            }
            .padding(.bottom, 4)
            if model.categories.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Measuring folders…").font(.system(size: 11)).foregroundColor(.secondary)
                }
                .padding(.vertical, 8)
            }
            ForEach(model.categories) { c in
                BreakdownRow(category: c) { model.openCategory(c) }
            }
        }
    }
}

struct BreakdownRow: View {
    let category: StorageCategory
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: category.symbol)
                    .font(.system(size: 12))
                    .foregroundColor(category.color)
                    .frame(width: 18)
                Text(category.name).font(.system(size: 13))
                Spacer()
                Text(Bytes.string(category.bytes)).font(.system(size: 13)).monospacedDigit()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.secondary)
                    .opacity(category.path == nil ? 0 : 1)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(category.path == nil
              ? "macOS, APFS snapshots, other users and folders Disk Doctor isn't allowed to read"
              : "Explore \(category.name)")
    }
}

// MARK: - Explore tab

struct ExploreTab: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        VStack(spacing: 0) {
            ExploreToolbar(model: model)
            Rectangle().fill(Theme.hairline).frame(height: 1)
            if model.isExploring {
                CenteredMessage(text: model.exploreMode == 1 ? "Searching for files over 200 MB…" : "Measuring folders…",
                                spinner: true)
            } else if model.exploreEntries.isEmpty {
                CenteredMessage(text: "Nothing here, or Disk Doctor can't read this folder.\nGrant Full Disk Access in ⚙︎ for complete results.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(model.exploreEntries) { e in
                            ExploreRow(entry: e,
                                       maxBytes: model.exploreEntries.first?.bytes ?? 1,
                                       showPath: model.exploreMode == 1,
                                       open: { model.exploreOpen(e) },
                                       reveal: { model.reveal(e.path) })
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                }
            }
        }
    }
}

struct ExploreToolbar: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        HStack(spacing: 8) {
            Button { model.exploreBack() } label: {
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .semibold))
            }
            .buttonStyle(.borderless)
            .disabled(!model.canGoBack)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.exploreStack.last?.title ?? "Home")
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Text(FS.pretty(model.exploreStack.last?.path ?? FS.home))
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Picker("", selection: Binding(get: { model.exploreMode }, set: { model.setExploreMode($0) })) {
                Text("Folders").tag(0)
                Text("Large files").tag(1)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 150)
            Button { model.reveal(model.exploreStack.last?.path ?? FS.home) } label: {
                Image(systemName: "folder").font(.system(size: 12))
            }
            .buttonStyle(.borderless)
            .help("Reveal in Finder")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}

struct ExploreRow: View {
    let entry: ExploreEntry
    let maxBytes: Int64
    let showPath: Bool
    let open: () -> Void
    let reveal: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: Icons.image(entry.path))
                .resizable()
                .frame(width: 18, height: 18)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.name)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if showPath {
                    Text(FS.pretty(FS.parent(entry.path)))
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                } else {
                    SizeBar(fraction: maxBytes > 0 ? Double(entry.bytes) / Double(maxBytes) : 0)
                        .frame(height: 3)
                }
            }
            Spacer(minLength: 8)
            Text(Bytes.string(entry.bytes))
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundColor(.secondary)
            Button(action: reveal) {
                Image(systemName: "magnifyingglass").font(.system(size: 11))
            }
            .buttonStyle(.borderless)
            .help("Reveal in Finder")
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.secondary)
                .opacity(entry.isDir ? 1 : 0)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
        .onTapGesture { if entry.isDir { open() } }
    }
}

// MARK: - Cleanup tab

struct CleanupTab: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        VStack(spacing: 0) {
            if model.isScanningCleanup && model.items.isEmpty {
                CenteredMessage(text: "Looking for things you can safely remove…", spinner: true)
            } else if model.items.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "sparkles").font(.system(size: 26)).foregroundColor(Theme.success)
                    Text("Nothing worth cleaning right now").font(.system(size: 12))
                    if let r = model.lastResult {
                        Text(r.summary).font(.system(size: 11)).foregroundColor(Theme.success)
                    }
                    Button("Scan again") { model.rescanCleanup() }
                        .buttonStyle(.borderless)
                        .foregroundColor(Theme.accent)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                CleanupToolbar(model: model)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(model.groupsPresent, id: \.self) { g in
                            GroupHeader(group: g, bytes: model.bytesIn(g))
                            ForEach(model.itemsIn(g)) { item in
                                CleanRow(item: item,
                                         toggle: { model.toggle(item.id) },
                                         reveal: { model.reveal(item.paths.first ?? FS.home) })
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
                }
                CleanupFooter(model: model)
            }
        }
    }
}

struct CleanupToolbar: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        HStack(spacing: 12) {
            Text("\(model.items.count) items · \(Bytes.string(model.allBytes))")
                .foregroundColor(.secondary)
            Spacer()
            Button("Safe only") { model.selectSafe() }
            Button("All") { model.selectAll() }
            Button("None") { model.selectNone() }
            Button { model.rescanCleanup() } label: { Image(systemName: "arrow.clockwise") }
                .help("Scan again")
                .disabled(model.isScanningCleanup)
        }
        .buttonStyle(.borderless)
        .font(.system(size: 11))
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }
}

struct GroupHeader: View {
    let group: CleanGroup
    let bytes: Int64
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: group.symbol).font(.system(size: 10)).foregroundColor(.secondary)
            Text(group.title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.4)
                .foregroundColor(.secondary)
            Spacer()
            Text(Bytes.string(bytes)).font(.system(size: 10)).foregroundColor(.secondary).monospacedDigit()
        }
        .padding(.horizontal, 4)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }
}

struct ItemIcon: View {
    let item: CleanItem
    var body: some View {
        Group {
            if let p = item.iconPath {
                Image(nsImage: Icons.image(p)).resizable()
            } else {
                Image(systemName: item.group.symbol)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .frame(width: 20, height: 20)
                    .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Theme.surface))
            }
        }
        .frame(width: 20, height: 20)
    }
}

struct CleanRow: View {
    let item: CleanItem
    let toggle: () -> Void
    let reveal: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: item.selected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 15))
                .foregroundColor(item.selected ? Theme.accent : Color.secondary)
                .padding(.top, 1)
            ItemIcon(item: item)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    SafetyBadge(safety: item.safety)
                }
                Text(item.reason)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(item.subtitle)
                    .font(.system(size: 10))
                    .foregroundColor(Color.secondary.opacity(0.8))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(item.paths.map { FS.pretty($0) }.joined(separator: "\n"))
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 4) {
                Text(Bytes.string(item.bytes))
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                Button(action: reveal) {
                    Image(systemName: "magnifyingglass").font(.system(size: 10))
                }
                .buttonStyle(.borderless)
                .help("Reveal in Finder")
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 4)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(item.selected ? Theme.accent.opacity(0.08) : Color.clear))
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
    }
}

struct PrimaryButtonLabel: View {
    let title: String
    let color: Color
    var body: some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Capsule().fill(color))
    }
}

struct CleanupFooter: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
            if model.isCleaning {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Cleaning up…").font(.system(size: 12))
                }
                .padding(.horizontal, 16)
            } else if model.confirming {
                ConfirmBox(model: model).padding(.horizontal, 16)
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(model.selectedCount) selected").font(.system(size: 12, weight: .medium))
                        if let r = model.lastResult {
                            Text(r.summary).font(.system(size: 10)).foregroundColor(Theme.success)
                        }
                    }
                    Spacer()
                    Button { model.confirming = true } label: {
                        PrimaryButtonLabel(title: "Clean up \(Bytes.string(model.selectedBytes))",
                                           color: model.selectedCount == 0 ? Color.gray.opacity(0.4) : Theme.accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(model.selectedCount == 0)
                }
                .padding(.horizontal, 16)
            }
        }
        .padding(.bottom, 10)
    }
}

struct ConfirmBox: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        let permanent = model.permanentSelected
        let trash = model.trashSelected
        VStack(alignment: .leading, spacing: 6) {
            if !permanent.isEmpty {
                Label("Permanently delete \(Bytes.string(permanent.reduce(Int64(0)) { $0 + $1.bytes })) · \(permanent.count) item\(permanent.count == 1 ? "" : "s")",
                      systemImage: "xmark.bin")
                    .font(.system(size: 11))
            }
            if !trash.isEmpty {
                Label("Move \(Bytes.string(trash.reduce(Int64(0)) { $0 + $1.bytes })) to Trash · \(trash.count) item\(trash.count == 1 ? "" : "s")",
                      systemImage: "trash")
                    .font(.system(size: 11))
            }
            if model.reviewSelectedCount > 0 {
                Text("\(model.reviewSelectedCount) selected item\(model.reviewSelectedCount == 1 ? " is" : "s are") marked Review — make sure you don't need them.")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { model.confirming = false }
                    .buttonStyle(.borderless)
                    .font(.system(size: 12))
                Button { model.performCleanup() } label: {
                    PrimaryButtonLabel(title: "Confirm",
                                       color: model.isDestructiveSelection ? Theme.danger : Theme.accent)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Popover root & menu bar label

struct PopoverView: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HeaderView(model: model)
            Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16).padding(.bottom, 12)
            CapacityView(model: model)
            TabBar(model: model)
            Group {
                if model.tab == 0 {
                    OverviewTab(model: model)
                } else if model.tab == 1 {
                    ExploreTab(model: model)
                } else {
                    CleanupTab(model: model)
                }
            }
            .frame(height: 360)
            FooterView(model: model)
        }
        .frame(width: 400)
    }
}

struct MenuBarLabel: View {
    @ObservedObject var model: DiskModel
    var body: some View {
        let status = StorageStatus(model.volume)
        HStack(spacing: 3) {
            Image(systemName: status == .critical ? "exclamationmark.triangle.fill"
                  : (status == .low ? "internaldrive.fill" : "internaldrive"))
            if model.menuBarStyle != 2 {
                Text(model.menuBarText)
            }
        }
    }
}

// MARK: - App entry point

@main
struct DiskDoctorApp: App {
    @StateObject private var model = DiskModel()

    var body: some Scene {
        MenuBarExtra {
            PopoverView(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}
