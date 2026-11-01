import AppKit
import UniformTypeIdentifiers

/// @witness CommandLineModeTests
/// @witness LargeFileTests.testQuickActionPacksThem
extension AppDelegate {
    func runCommand(_ cmd: LaunchCommand) {
        switch cmd {
        case .setDefault:
            setDefaultHandler { _ in self.finishCommand() }
        case .installQuickActions:
            let count = QuickActions.installAll()
            print("\(count) Quick Actions installed: \(QuickActions.servicesDir)")
            self.finishCommand()
        case .extractHere(let paths):
            processArchives(VolumeSets.firstVolumes(paths), dest: { ($0 as NSString).deletingLastPathComponent })
        case .extractFolder(let paths):
            processArchives(VolumeSets.firstVolumes(paths), dest: { Ops.folderNamedAfterArchive($0) })
        case .extractTo(let paths):
            let list = VolumeSets.firstVolumes(paths)
            guard let first = list.first,
                  let dest = Dialogs.chooseFolder(title: loc.t("panel_extract_destination"), prompt: loc.t("extract"),
                                               initial: (first as NSString).deletingLastPathComponent) else {
                self.finishCommand(); return
            }
            processArchives(list, dest: { _ in dest })
        case .test(let paths):
            testArchives(VolumeSets.firstVolumes(paths))
        case .compress(let items):
            let existing = items.filter { FileManager.default.fileExists(atPath: $0) }
            guard !existing.isEmpty else { self.finishCommand(); return }
            var opts = CompressOptions.withDefaults(for: existing)
            if let f = DebugVariable.format.value(),
               let fmt = ArchiveFormat.allCases.first(where: { $0.ext == f }) {
                opts.format = fmt
                opts.archivePath = CompressOptions.defaultArchivePath(for: existing, format: fmt)
                opts.password = DebugVariable.password.value()
                opts.encryptNames = DebugVariable.encryptNames.value() != nil
            }
            Ops.compress(items: existing, options: opts, host: nil) { ok, path in
                if ok, Prefs.revealAfterCompress { Ops.revealInFinder(path) }
                self.finishCommand()
            }
        case .compressDialog(let items):
            let existing = items.filter { FileManager.default.fileExists(atPath: $0) }
            guard !existing.isEmpty else { self.finishCommand(); return }
            compressWithDialog(items: existing, host: nil) { _ in self.finishCommand() }
        }
    }

    private func processArchives(_ archives: [String], dest: @escaping (String) -> String, index: Int = 0) {
        guard index < archives.count else { finishCommand(); return }
        let archive = archives[index]
        var pw: String?
        guard let info = Ops.listInteractive(archive: archive, password: &pw) else {
            processArchives(archives, dest: dest, index: index + 1)
            return
        }
        let target = dest(archive)
        Ops.extract(.init(info: info, names: nil, dest: target), password: pw, host: nil) { [weak self] ok, _ in
            if ok, index == archives.count - 1 { Ops.revealExtracted(info: info, names: nil, dest: target) }
            self?.processArchives(archives, dest: dest, index: index + 1)
        }
    }

    private func testArchives(_ archives: [String], index: Int = 0) {
        guard index < archives.count else { finishCommand(); return }
        let archive = archives[index]
        var pw: String?
        guard let info = Ops.listInteractive(archive: archive, password: &pw) else {
            testArchives(archives, index: index + 1)
            return
        }
        Ops.test(info: info, password: pw, host: nil) { [weak self] _, _ in
            self?.testArchives(archives, index: index + 1)
        }
    }

    /// @witness CommandLineModeTests
    private func finishCommand() {
        OperationCenter.afterAll { NSApp.terminate(nil) }
    }

    func setDefaultHandler(completion: @escaping (Error?) -> Void) {
        guard let rar = UTType("com.rarlab.rar-archive") ?? UTType(filenameExtension: "rar") else { completion(nil); return }
        NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: rar) { err in
            MainLoop.later { completion(err) }
        }
    }
}
