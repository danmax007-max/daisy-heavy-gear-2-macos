import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum SourceKind: String {
    case none = "Not selected"
    case folder = "Extracted Game Folder"
    case iso = "ISO Disc Image (.iso)"
    case binCue = "BIN/CUE Disc Image (.bin)"
}

struct CmdError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

final class BuilderModel: ObservableObject {
    @Published var sourceURL: URL?
    @Published var musicFolderURL: URL?
    @Published var outputRootURL: URL
    @Published var enable4K: Bool = true
    @Published var isBuilding: Bool = false
    @Published var progress: Double = 0.0
    @Published var statusText: String = "Select an extracted Heavy Gear 2 folder, .iso, or .bin disc image."
    @Published var logText: String = ""
    @Published var builtGameAppURL: URL?

    private let fm = FileManager.default

    init() {
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.outputRootURL = appSupport.appendingPathComponent("HG2MacBuilder", isDirectory: true)
        let candidateApp = outputRootURL
            .appendingPathComponent("Output", isDirectory: true)
            .appendingPathComponent("Heavy Gear 2.app", isDirectory: true)
        if fm.fileExists(atPath: candidateApp.path) {
            self.builtGameAppURL = candidateApp
        }
    }

    var sourceKind: SourceKind {
        guard let url = sourceURL else { return .none }
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
            return .folder
        }
        let ext = url.pathExtension.lowercased()
        if ext == "iso" { return .iso }
        if ext == "bin" { return .binCue }
        return .folder
    }

    func choosePrimarySource() {
        let panel = NSOpenPanel()
        panel.title = "Select Heavy Gear 2 Folder or Disc Image (.iso / .bin)"
        panel.message = "Choose an extracted Heavy Gear 2 folder, or a .iso / .bin disc image."
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        var types: [UTType] = [.folder, .diskImage]
        if let isoType = UTType(filenameExtension: "iso") { types.append(isoType) }
        if let binType = UTType(filenameExtension: "bin") { types.append(binType) }
        panel.allowedContentTypes = types

        if panel.runModal() == .OK, let url = panel.url {
            sourceURL = url
            if sourceKind == .binCue {
                let cueExists = findMatchingCue(for: url) != nil
                let hasBchunk = findExecutable("bchunk") != nil
                if !hasBchunk {
                    statusText = "BIN selected. Note: install bchunk (`brew install bchunk`) to auto-extract .iso + track02..19.wav, or provide an extracted folder / Music folder."
                } else if !cueExists {
                    statusText = "BIN selected, but matching .cue file was not found beside \(url.lastPathComponent). Provide .cue or a Music/ folder."
                } else {
                    statusText = "Ready: BIN/CUE disc detected (bchunk will extract ISO + CD audio tracks)."
                }
            } else if sourceKind == .iso {
                statusText = "Ready: ISO disc image selected. Build will mount read-only and extract game files."
            } else {
                statusText = "Ready: Extracted game folder selected."
            }
        }
    }

    func chooseMusicFolder() {
        let panel = NSOpenPanel()
        panel.title = "Select Optional CD Music Folder (track02.wav .. track19.wav)"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            musicFolderURL = url
            appendLog("Selected CD Music folder: \(url.path)")
        }
    }

    func chooseOutputFolder() {
        let panel = NSOpenPanel()
        panel.title = "Select Build Workspace / Output Directory"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            outputRootURL = url
            appendLog("Workspace root set to: \(url.path)")
        }
    }

    func openOutputFolder() {
        NSWorkspace.shared.open(outputRootURL)
    }

    func launchBuiltGame() {
        let cmdURL = outputRootURL.appendingPathComponent("Launch Heavy Gear 2.command")
        if fm.fileExists(atPath: cmdURL.path) {
            NSWorkspace.shared.open(cmdURL)
        } else if let app = builtGameAppURL {
            NSWorkspace.shared.open(app)
        }
    }

    func startBuild() {
        guard let src = sourceURL else {
            statusText = "Please select a source folder, .iso, or .bin first."
            return
        }
        guard !isBuilding else { return }

        isBuilding = true
        progress = 0.02
        logText = ""
        builtGameAppURL = nil
        statusText = "Starting build..."

        let musicOverride = musicFolderURL
        let workRoot = outputRootURL
        let want4K = enable4K
        let kind = sourceKind

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try self.runBuildPipeline(source: src, kind: kind, musicOverride: musicOverride, workRoot: workRoot, enable4K: want4K)
            } catch {
                self.setStatus("Build failed: \(error.localizedDescription)", progress: self.progress)
                self.appendLog("ERROR: \(error.localizedDescription)")
                self.finishBuilding()
            }
        }
    }

    // MARK: - Core Pipeline

    private func runBuildPipeline(source: URL, kind: SourceKind, musicOverride: URL?, workRoot: URL, enable4K: Bool) throws {
        try fm.createDirectory(at: workRoot, withIntermediateDirectories: true)
        let backupDir = workRoot.appendingPathComponent("Backup_Packed", isDirectory: true)
        let outputDir = workRoot.appendingPathComponent("Output", isDirectory: true)
        try fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: outputDir, withIntermediateDirectories: true)

        setStatus("Checking macOS toolchain prerequisites...", progress: 0.05)
        try checkPrerequisites()

        let (patchesDir, stubsDir) = try locateBundledAssets()
        appendLog("Using patches: \(patchesDir.path)")
        appendLog("Using stubs:   \(stubsDir.path)")

        let extractedDir: URL
        switch kind {
        case .folder:
            extractedDir = source
            appendLog("Using extracted game folder directly: \(extractedDir.path)")
        case .iso:
            setStatus("Mounting and extracting ISO image...", progress: 0.12)
            let dest = workRoot.appendingPathComponent("HeavyGear2_Extracted", isDirectory: true)
            try extractFromISO(isoURL: source, into: dest, outputDir: outputDir)
            extractedDir = dest
        case .binCue:
            setStatus("Splitting BIN/CUE disc image with bchunk...", progress: 0.12)
            let dest = workRoot.appendingPathComponent("HeavyGear2_Extracted", isDirectory: true)
            try extractFromBinCue(binURL: source, into: dest, workRoot: workRoot, outputDir: outputDir)
            extractedDir = dest
        case .none:
            throw CmdError(message: "No input source selected.")
        }

        if let musicSrc = musicOverride {
            setStatus("Copying CD audio tracks from Music folder...", progress: 0.25)
            try copyMusicTracks(from: musicSrc, into: extractedDir)
        }

        try verifyCoreGameBinaries(in: extractedDir)

        setStatus("Preparing nullmoth/daisy (ad7f83d) and Python venv...", progress: 0.32)
        let daisyDir = workRoot.appendingPathComponent("daisy", isDirectory: true)
        let venvDir = workRoot.appendingPathComponent("daisy-venv", isDirectory: true)
        try prepareDaisyAndVenv(daisyDir: daisyDir, venvDir: venvDir, patchesDir: patchesDir)

        setStatus("Compiling clean-room anet2.dll and Dxver.dll stubs...", progress: 0.50)
        try compileStubs(stubsDir: stubsDir, extractedDir: extractedDir, backupDir: backupDir)

        setStatus("Configuring game assets, fonts, and OPTIONS.CFG...", progress: 0.62)
        try stageGameEnvironment(extractedDir: extractedDir, outputDir: outputDir, enable4K: enable4K)

        setStatus("Building Heavy Gear 2.app (arm64) with DAISY...", progress: 0.72)
        try buildGameWithDaisy(daisyDir: daisyDir, venvDir: venvDir, extractedDir: extractedDir, outputDir: outputDir)

        setStatus("Writing Launch Heavy Gear 2.command...", progress: 0.94)
        let gameApp = outputDir.appendingPathComponent("Heavy Gear 2.app", isDirectory: true)
        try writeLauncherScript(workRoot: workRoot, extractedDir: extractedDir, gameApp: gameApp)

        DispatchQueue.main.async {
            self.builtGameAppURL = gameApp
        }
        setStatus("Build complete! Ready to launch Heavy Gear 2.app.", progress: 1.0)
        appendLog("SUCCESS: \(gameApp.path)")
        finishBuilding()
    }

    // MARK: - Dual Input Handlers (.bin/.cue, .iso, folder)

    private func findMatchingCue(for binURL: URL) -> URL? {
        let base = binURL.deletingPathExtension()
        for ext in ["cue", "CUE"] {
            let candidate = base.appendingPathExtension(ext)
            if fm.fileExists(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    private func extractFromBinCue(binURL: URL, into extractedDir: URL, workRoot: URL, outputDir: URL) throws {
        guard let bchunk = findExecutable("bchunk") else {
            throw CmdError(message: "bchunk not installed. Run `brew install bchunk` to extract .bin/.cue disc images, or select an already-extracted folder + Music/ directory.")
        }
        guard let cueURL = findMatchingCue(for: binURL) else {
            throw CmdError(message: "Matching .cue file not found for \(binURL.lastPathComponent). Place the .cue sheet next to the .bin or provide a Music/ folder with an extracted directory.")
        }

        let splitDir = workRoot.appendingPathComponent("bin_split_tmp", isDirectory: true)
        try? fm.removeItem(at: splitDir)
        try fm.createDirectory(at: splitDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: splitDir) }

        let prefix = splitDir.appendingPathComponent("hg2_track").path
        appendLog("Running: \(bchunk) \"\(binURL.path)\" \"\(cueURL.path)\" \"\(prefix)\"")
        try runProcess(bchunk, args: [binURL.path, cueURL.path, prefix], cwd: splitDir)

        let items = try fm.contentsOfDirectory(at: splitDir, includingPropertiesForKeys: nil)
        guard let isoURL = items.first(where: { $0.pathExtension.lowercased() == "iso" }) else {
            throw CmdError(message: "bchunk did not produce an .iso data track.")
        }

        let musicDir = extractedDir.appendingPathComponent("Music", isDirectory: true)
        try fm.createDirectory(at: musicDir, withIntermediateDirectories: true)
        if let ffmpeg = findExecutable("ffmpeg") {
            let cdrs = items.filter { $0.pathExtension.lowercased() == "cdr" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            for cdr in cdrs {
                let name = cdr.deletingPathExtension().lastPathComponent
                let trackNum = String(name.suffix(2))
                let wavDest = musicDir.appendingPathComponent("track\(trackNum).wav")
                if !fm.fileExists(atPath: wavDest.path) {
                    try runProcess(ffmpeg, args: ["-y", "-v", "error", "-f", "s16le", "-ar", "44100", "-ac", "2", "-i", cdr.path, wavDest.path])
                }
            }
            appendLog("Converted \(cdrs.count) Red Book .cdr audio track(s) into \(musicDir.path)")
        } else {
            appendLog("Note: ffmpeg not found; skipped .cdr -> .wav audio track conversion.")
        }

        try extractFromISO(isoURL: isoURL, into: extractedDir, outputDir: outputDir)
    }

    private func extractFromISO(isoURL: URL, into extractedDir: URL, outputDir: URL) throws {
        try fm.createDirectory(at: extractedDir, withIntermediateDirectories: true)
        let mountPoint = try mountISO(isoURL)
        defer {
            appendLog("Detaching ISO mount: \(mountPoint.path)")
            _ = try? runProcessOutput("/usr/bin/hdiutil", args: ["detach", mountPoint.path])
            if fm.fileExists(atPath: mountPoint.path) {
                _ = try? runProcessOutput("/usr/bin/hdiutil", args: ["detach", "-force", mountPoint.path])
            }
        }
        appendLog("Mounted ISO at \(mountPoint.path)")

        // Stage CD check asset (SETUP/LOOP.WAV) directly from disc if present
        if let loopSrc = findCaseInsensitiveFile(named: "LOOP.WAV", under: mountPoint, maxDepth: 2) {
            let cdSetup = outputDir
                .appendingPathComponent("CD_D", isDirectory: true)
                .appendingPathComponent("SETUP", isDirectory: true)
            try fm.createDirectory(at: cdSetup, withIntermediateDirectories: true)
            let loopDst = cdSetup.appendingPathComponent("LOOP.WAV")
            if !fm.fileExists(atPath: loopDst.path) {
                try fm.copyItem(at: loopSrc, to: loopDst)
                appendLog("Copied disc check asset to \(loopDst.path)")
            }
        }

        // Handle InstallShield CABs if present, plus copy flat disc folders/files
        let cab1 = findCaseInsensitiveFile(named: "data1.cab", under: mountPoint, maxDepth: 2)
        if let cabURL = cab1 {
            if let unshield = findExecutable("unshield") {
                appendLog("Found InstallShield archive (\(cabURL.lastPathComponent)); extracting with unshield...")
                let tmpUnpack = extractedDir.deletingLastPathComponent().appendingPathComponent("_unshield_tmp", isDirectory: true)
                try? fm.removeItem(at: tmpUnpack)
                try fm.createDirectory(at: tmpUnpack, withIntermediateDirectories: true)
                defer { try? fm.removeItem(at: tmpUnpack) }
                _ = try? runProcessOutput(unshield, args: ["-d", tmpUnpack.path, "x", cabURL.path])
                if let exeFound = findCaseInsensitiveFile(named: "Heavy Gear 2.exe", under: tmpUnpack, maxDepth: 4) {
                    let rootOnCab = exeFound.deletingLastPathComponent()
                    try mergeDirectoryContents(from: rootOnCab, to: extractedDir)
                } else {
                    try mergeDirectoryContents(from: tmpUnpack, to: extractedDir)
                }
            } else {
                appendLog("Note: data1.cab detected on ISO, but `unshield` is not installed (`brew install unshield`). Trying flat copy / checking existing files...")
            }
        }

        // Copy flat disc layout folders/files (if any game files live directly on the ISO)
        try mergeDirectoryContents(from: mountPoint, to: extractedDir)
    }

    private func mountISO(_ isoURL: URL) throws -> URL {
        let out = try runProcessOutput("/usr/bin/hdiutil", args: ["attach", "-nobrowse", "-readonly", "-plist", isoURL.path], separateStderr: true)
        guard let data = out.data(using: .utf8),
              let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let entities = plist["system-entities"] as? [[String: Any]] else {
            throw CmdError(message: "Failed to parse hdiutil plist output for \(isoURL.lastPathComponent).")
        }
        for ent in entities {
            if let mp = ent["mount-point"] as? String, !mp.isEmpty {
                return URL(fileURLWithPath: mp, isDirectory: true)
            }
        }
        throw CmdError(message: "ISO attached, but no mount-point found in hdiutil output.")
    }

    private func mergeDirectoryContents(from src: URL, to dst: URL) throws {
        try fm.createDirectory(at: dst, withIntermediateDirectories: true)
        let children = try fm.contentsOfDirectory(at: src, includingPropertiesForKeys: [.isDirectoryKey])
        for item in children {
            let name = item.lastPathComponent
            if name.hasPrefix(".") || name.caseInsensitiveCompare("System Volume Information") == .orderedSame {
                continue
            }
            let target = dst.appendingPathComponent(name)
            var isDir: ObjCBool = false
            fm.fileExists(atPath: item.path, isDirectory: &isDir)
            if isDir.boolValue {
                try mergeDirectoryContents(from: item, to: target)
            } else if !fm.fileExists(atPath: target.path) {
                try fm.copyItem(at: item, to: target)
            }
        }
    }

    private func copyMusicTracks(from src: URL, into extractedDir: URL) throws {
        let musicDst = extractedDir.appendingPathComponent("Music", isDirectory: true)
        try fm.createDirectory(at: musicDst, withIntermediateDirectories: true)
        let files = try fm.contentsOfDirectory(at: src, includingPropertiesForKeys: nil)
        var count = 0
        for f in files where f.pathExtension.lowercased() == "wav" {
            let dst = musicDst.appendingPathComponent(f.lastPathComponent)
            if !fm.fileExists(atPath: dst.path) {
                try fm.copyItem(at: f, to: dst)
                count += 1
            }
        }
        appendLog("Copied \(count) WAV track(s) into \(musicDst.path)")
    }

    // MARK: - Toolchain, Patches, Stubs & Build

    private func checkPrerequisites() throws {
        _ = try runProcessOutput("/usr/bin/xcode-select", args: ["-p"])
        for tool in ["git", "python3"] {
            if findExecutable(tool) == nil {
                throw CmdError(message: "Required tool `\(tool)` not found in PATH.")
            }
        }
        if findExecutable("i686-w64-mingw32-gcc") == nil {
            throw CmdError(message: "Missing `i686-w64-mingw32-gcc`. Install via `brew install mingw-w64`.")
        }
        if findExecutable("ffmpeg") == nil {
            appendLog("Warning: `ffmpeg` not found (`brew install ffmpeg`). AVI cutscenes and BIN/CUE track conversion require ffmpeg.")
        }
    }

    private func verifyCoreGameBinaries(in dir: URL) throws {
        let required = ["Heavy Gear 2.exe", "hg2sim.dll", "shell.dll"]
        for name in required {
            if findCaseInsensitiveFile(named: name, under: dir, maxDepth: 1) == nil {
                throw CmdError(message: "Missing `\(name)` in \(dir.path). Ensure the extracted Heavy Gear 2 installation files are present (if your ISO uses an encrypted/custom InstallShield 5 cabinet, install once with CrossOver/Wine and select the installed folder).")
            }
        }
    }

    private func locateBundledAssets() throws -> (URL, URL) {
        if let res = Bundle.main.resourceURL {
            let p = res.appendingPathComponent("patches", isDirectory: true)
            let s = res.appendingPathComponent("stubs", isDirectory: true)
            if fm.fileExists(atPath: p.path) && fm.fileExists(atPath: s.path) {
                return (p, s)
            }
        }
        // Fallback: next to repository root when run from builder-app/build
        let exe = Bundle.main.bundleURL
        let candidates = [
            exe.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent(),
            outputRootURL
        ]
        for base in candidates {
            let p = base.appendingPathComponent("patches", isDirectory: true)
            let s = base.appendingPathComponent("stubs", isDirectory: true)
            if fm.fileExists(atPath: p.path) && fm.fileExists(atPath: s.path) {
                return (p, s)
            }
        }
        throw CmdError(message: "Could not locate bundled `patches/` and `stubs/` directories.")
    }

    private func prepareDaisyAndVenv(daisyDir: URL, venvDir: URL, patchesDir: URL) throws {
        let git = findExecutable("git")!
        if !fm.fileExists(atPath: daisyDir.appendingPathComponent(".git").path) {
            appendLog("Cloning nullmoth/daisy (ad7f83d)...")
            try runProcess(git, args: ["clone", "https://github.com/nullmoth/daisy.git", daisyDir.path])
            try runProcess(git, args: ["-C", daisyDir.path, "checkout", "ad7f83d"])
        }

        // Apply patchset if d3d6.m is not yet installed
        if !fm.fileExists(atPath: daisyDir.appendingPathComponent("runtime/d3d6.m").path) {
            let applyScript = patchesDir.appendingPathComponent("apply_daisy_patches.sh")
            try runProcess("/bin/bash", args: [applyScript.path, daisyDir.path])
        } else {
            appendLog("DAISY runtime patches already present in \(daisyDir.path).")
        }

        let pyVenv = venvDir.appendingPathComponent("bin/python")
        if !fm.fileExists(atPath: pyVenv.path) {
            let py3 = findExecutable("python3")!
            appendLog("Creating Python virtualenv at \(venvDir.path)...")
            try runProcess(py3, args: ["-m", "venv", venvDir.path])
            let pip = venvDir.appendingPathComponent("bin/pip").path
            let req = daisyDir.appendingPathComponent("requirements.txt")
            if fm.fileExists(atPath: req.path) {
                try runProcess(pip, args: ["install", "-r", req.path])
            }
        }
    }

    private func compileStubs(stubsDir: URL, extractedDir: URL, backupDir: URL) throws {
        let mingw = findExecutable("i686-w64-mingw32-gcc")!

        // anet2.dll
        let anetTarget = findCaseInsensitiveFile(named: "anet2.dll", under: extractedDir, maxDepth: 1)
            ?? extractedDir.appendingPathComponent("anet2.dll")
        let anetBak = backupDir.appendingPathComponent("anet2.dll")
        if fm.fileExists(atPath: anetTarget.path) && !fm.fileExists(atPath: anetBak.path) {
            try fm.copyItem(at: anetTarget, to: anetBak)
        }
        try runProcess(mingw, args: [
            "-m32", "-O2", "-shared", "-nostdlib", "-Wl,--entry,_DllMain@12",
            stubsDir.appendingPathComponent("anet2_stub.c").path,
            stubsDir.appendingPathComponent("anet2_stub.def").path,
            "-o", anetTarget.path
        ])
        appendLog("Compiled stub: \(anetTarget.lastPathComponent)")

        // Dxver.dll
        let dxverTarget = findCaseInsensitiveFile(named: "Dxver.dll", under: extractedDir, maxDepth: 1)
            ?? extractedDir.appendingPathComponent("Dxver.dll")
        let dxverBak = backupDir.appendingPathComponent("Dxver.dll")
        if fm.fileExists(atPath: dxverTarget.path) && !fm.fileExists(atPath: dxverBak.path) {
            try fm.copyItem(at: dxverTarget, to: dxverBak)
        }
        try runProcess(mingw, args: [
            "-m32", "-O2", "-shared", "-nostdlib", "-Wl,--entry,_DllMain@12",
            stubsDir.appendingPathComponent("dxver_stub.c").path,
            stubsDir.appendingPathComponent("dxver_stub.def").path,
            "-o", dxverTarget.path
        ])
        appendLog("Compiled stub: \(dxverTarget.lastPathComponent)")
    }

    private func stageGameEnvironment(extractedDir: URL, outputDir: URL, enable4K: Bool) throws {
        // Update OPTIONS.CFG if present
        if enable4K, let optsURL = findCaseInsensitiveFile(named: "OPTIONS.CFG", under: extractedDir.appendingPathComponent("Shell"), maxDepth: 2) {
            var text = try String(contentsOf: optsURL, encoding: .utf8)
            if let regex = try? NSRegularExpression(pattern: "ScreenResolutionWH\\s+\\d+\\s+\\d+") {
                let range = NSRange(text.startIndex..<text.endIndex, in: text)
                text = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: "ScreenResolutionWH\t3840\t2160")
                try text.write(to: optsURL, atomically: true, encoding: .utf8)
                appendLog("Updated \(optsURL.lastPathComponent) to 3840x2160.")
            }
        }

        // Symlink Output/data -> extractedDir and Output/drive_d -> Output/CD_D
        let dataLink = outputDir.appendingPathComponent("data")
        if !fm.fileExists(atPath: dataLink.path) {
            try? fm.createSymbolicLink(at: dataLink, withDestinationURL: extractedDir)
        }
        let cdDir = outputDir.appendingPathComponent("CD_D", isDirectory: true)
        let cdSetup = cdDir.appendingPathComponent("SETUP", isDirectory: true)
        try fm.createDirectory(at: cdSetup, withIntermediateDirectories: true)
        let driveDLink = outputDir.appendingPathComponent("drive_d")
        if !fm.fileExists(atPath: driveDLink.path) {
            try? fm.createSymbolicLink(at: driveDLink, withDestinationURL: cdDir)
        }

        let loopDst = cdSetup.appendingPathComponent("LOOP.WAV")
        if !fm.fileExists(atPath: loopDst.path),
           let loopSrc = findCaseInsensitiveFile(named: "LOOP.WAV", under: extractedDir, maxDepth: 2) {
            try fm.copyItem(at: loopSrc, to: loopDst)
        }

        // Stage fonts in Output/WINDOWS/fonts/
        let fontsDir = outputDir
            .appendingPathComponent("WINDOWS", isDirectory: true)
            .appendingPathComponent("fonts", isDirectory: true)
        try fm.createDirectory(at: fontsDir, withIntermediateDirectories: true)
        let macArial = URL(fileURLWithPath: "/System/Library/Fonts/Supplemental/Arial.ttf")
        let dstArial = fontsDir.appendingPathComponent("arial.ttf")
        if fm.fileExists(atPath: macArial.path) && !fm.fileExists(atPath: dstArial.path) {
            try? fm.copyItem(at: macArial, to: dstArial)
        }
        for fontName in ["EUM_____.TTF", "EUB_____.TTF", "s017016d.ttf"] {
            if let found = findCaseInsensitiveFile(named: fontName, under: extractedDir, maxDepth: 3) {
                let target = fontsDir.appendingPathComponent(fontName)
                if !fm.fileExists(atPath: target.path) {
                    try? fm.copyItem(at: found, to: target)
                }
            }
        }
    }

    private func buildGameWithDaisy(daisyDir: URL, venvDir: URL, extractedDir: URL, outputDir: URL) throws {
        let py = venvDir.appendingPathComponent("bin/python").path
        let buildCache = outputDir.appendingPathComponent("build_cache", isDirectory: true)
        let exeURL = findCaseInsensitiveFile(named: "Heavy Gear 2.exe", under: extractedDir, maxDepth: 1)
            ?? extractedDir.appendingPathComponent("Heavy Gear 2.exe")

        try runProcess(
            py,
            args: ["-I", "-B", "tools/build.py", extractedDir.path, buildCache.path, exeURL.lastPathComponent, "--auto", "--arch", "arm64"],
            cwd: daisyDir,
            extraEnv: ["DAISY_ARCH": "arm64", "MACOSX_DEPLOYMENT_TARGET": "13.0"]
        )

        let gameApp = outputDir.appendingPathComponent("Heavy Gear 2.app", isDirectory: true)
        try runProcess("/usr/bin/codesign", args: ["-s", "-", "-f", "--deep", gameApp.path])
        appendLog("Signed \(gameApp.path)")
    }

    private func writeLauncherScript(workRoot: URL, extractedDir: URL, gameApp: URL) throws {
        let cmdURL = workRoot.appendingPathComponent("Launch Heavy Gear 2.command")
        let script = """
        #!/bin/bash
        cd "\(extractedDir.path)" || exit 1

        read -r -p "Enable Metal Performance HUD? [y/N]: " ans
        case "$ans" in
            [yY]|[yY][eE][sS])
                export MTL_HUD_ENABLED=1
                echo "Metal HUD: ON"
                ;;
            *)
                unset MTL_HUD_ENABLED
                echo "Metal HUD: OFF"
                ;;
        esac

        exec "\(gameApp.appendingPathComponent("Contents/MacOS/HeavyGear2").path)"
        """
        try script.write(to: cmdURL, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: cmdURL.path)
        appendLog("Launcher written: \(cmdURL.path)")
    }

    // MARK: - Helpers

    private func findExecutable(_ name: String) -> String? {
        let searchPaths = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)",
            "/bin/\(name)"
        ]
        for p in searchPaths where fm.isExecutableFile(atPath: p) {
            return p
        }
        return nil
    }

    private func findCaseInsensitiveFile(named target: String, under root: URL, maxDepth: Int) -> URL? {
        guard let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }
        let baseComponents = root.pathComponents.count
        while let item = enumerator.nextObject() as? URL {
            let depth = item.pathComponents.count - baseComponents
            if depth > maxDepth {
                enumerator.skipDescendants()
                continue
            }
            if item.lastPathComponent.caseInsensitiveCompare(target) == .orderedSame {
                return item
            }
        }
        return nil
    }

    private func runProcess(_ launchPath: String, args: [String], cwd: URL? = nil, extraEnv: [String: String] = [:]) throws {
        _ = try runProcessOutput(launchPath, args: args, cwd: cwd, extraEnv: extraEnv, streamLogs: true)
    }

    @discardableResult
    private func runProcessOutput(_ launchPath: String, args: [String], cwd: URL? = nil, extraEnv: [String: String] = [:], streamLogs: Bool = false, separateStderr: Bool = false) throws -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: launchPath)
        proc.arguments = args
        if let cwd = cwd { proc.currentDirectoryURL = cwd }

        var env = ProcessInfo.processInfo.environment
        let extraPath = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        env["PATH"] = extraPath + ":" + (env["PATH"] ?? "")
        for (k, v) in extraEnv { env[k] = v }
        proc.environment = env

        let pipe = Pipe()
        let errPipe = separateStderr ? Pipe() : pipe
        proc.standardOutput = pipe
        proc.standardError = errPipe

        var chunks = Data()
        let lock = NSLock()
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let d = handle.availableData
            if d.isEmpty { return }
            lock.lock()
            chunks.append(d)
            lock.unlock()
            if streamLogs, let s = String(data: d, encoding: .utf8) {
                for line in s.split(separator: "\n") {
                    self.appendLog(String(line))
                }
            }
        }

        try proc.run()
        proc.waitUntilExit()
        pipe.fileHandleForReading.readabilityHandler = nil
        let rem = pipe.fileHandleForReading.readDataToEndOfFile()
        if !rem.isEmpty {
            lock.lock()
            chunks.append(rem)
            lock.unlock()
        }

        let output = String(data: chunks, encoding: .utf8) ?? ""
        if proc.terminationStatus != 0 {
            throw CmdError(message: "\(URL(fileURLWithPath: launchPath).lastPathComponent) exited with status \(proc.terminationStatus)")
        }
        return output
    }

    private func setStatus(_ text: String, progress: Double) {
        DispatchQueue.main.async {
            self.statusText = text
            self.progress = progress
        }
    }

    private func appendLog(_ line: String) {
        DispatchQueue.main.async {
            if !self.logText.isEmpty { self.logText += "\n" }
            self.logText += line
        }
    }

    private func finishBuilding() {
        DispatchQueue.main.async {
            self.isBuilding = false
        }
    }
}

struct ContentView: View {
    @StateObject private var model = BuilderModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Heavy Gear II — Apple Silicon Mac Builder")
                        .font(.title2.bold())
                    Text("Supports extracted game folders, .iso images, or .bin/.cue discs")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            GroupBox("1. Game Source & Options") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Primary Source (\(model.sourceKind.rawValue)):")
                                .font(.caption.bold())
                            Text(model.sourceURL?.path ?? "No folder or disc image selected")
                                .font(.system(.caption, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(model.sourceURL == nil ? .secondary : .primary)
                        }
                        Spacer()
                        Button("Choose Folder or .iso / .bin…") {
                            model.choosePrimarySource()
                        }
                        .disabled(model.isBuilding)
                    }

                    Divider()

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Optional CD Music Folder (track02.wav .. track19.wav):")
                                .font(.caption.bold())
                            Text(model.musicFolderURL?.path ?? "Auto-detected / Not selected")
                                .font(.system(.caption, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Choose Music Folder…") {
                            model.chooseMusicFolder()
                        }
                        .disabled(model.isBuilding)
                    }

                    Divider()

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Workspace & Output Location:")
                                .font(.caption.bold())
                            Text(model.outputRootURL.path)
                                .font(.system(.caption, design: .monospaced))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button("Change…") {
                            model.chooseOutputFolder()
                        }
                        .disabled(model.isBuilding)
                    }

                    Toggle("Configure 4K (3840x2160) fullscreen in OPTIONS.CFG", isOn: $model.enable4K)
                        .disabled(model.isBuilding)
                }
                .padding(6)
            }

            HStack(spacing: 12) {
                Button(action: { model.startBuild() }) {
                    Label(model.isBuilding ? "Building…" : "Build Heavy Gear 2.app", systemImage: "hammer.fill")
                        .frame(minWidth: 180)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.sourceURL == nil || model.isBuilding)

                Button("Open Workspace") {
                    model.openOutputFolder()
                }

                if model.builtGameAppURL != nil {
                    Button("Launch Game") {
                        model.launchBuiltGame()
                    }
                }

                Spacer()
            }

            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: model.progress)
                Text(model.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            GroupBox("Build Log") {
                ScrollViewReader { proxy in
                    ScrollView {
                        Text(model.logText.isEmpty ? "Ready." : model.logText)
                            .font(.system(.caption, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .id("LOG_END")
                    }
                    .onChange(of: model.logText) { _ in
                        withAnimation { proxy.scrollTo("LOG_END", anchor: .bottom) }
                    }
                }
                .frame(minHeight: 190)
            }
        }
        .padding(18)
        .frame(minWidth: 680, minHeight: 540)
    }
}

@main
struct HG2MacBuilderApp: App {
    var body: some Scene {
        WindowGroup("HG2 Mac Builder") {
            ContentView()
        }
    }
}
