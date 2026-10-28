import AppKit

/// Moving items inside an archive: each keeps its name in the folder it goes into, a folder with everything in it.
/// The engines rename, which leaves the data as it is: a solid 7z takes seconds to delete from and a fraction of one
/// to rename in. Every change writes the archive anew beside the old one.
extension Ops {
    /// The bytes free on the volume holding `path`; nil when they cannot be read. A test gives its own.
    nonisolated(unsafe) static var freeBytes: (String) -> Int64? = { path in
        let key = URLResourceKey.volumeAvailableCapacityForImportantUsageKey
        return (try? URL(fileURLWithPath: path).resourceValues(forKeys: [key]))?.volumeAvailableCapacityForImportantUsage
    }

    /// What a move changes: the archive, the items in it, and the folder they go into, "" for the top.
    struct Move {
        let info: ArchiveInfo
        let names: [String]
        let folder: String
    }

    /// Deletes the replaced items once the moved ones are in their place; a test gives one that fails.
    nonisolated(unsafe) static var deleteReplaced: (ArchiveInfo, [String], String?, NSWindow?, @escaping (Bool, String?) -> Void)
        -> Void = { info, names, password, host, completion in
            delete(info: info, names: names, password: password, host: host, completion: completion)
        }

    /// Moves the items into the folder. An item already there stays as it is, and with nothing to move the archive is
    /// not written. Refused, with the reason, before anything is written: an archive in volumes or a compressed tar, a
    /// folder into itself, two items of one name, a rar name it would read as a pattern, too little free space for the
    /// archive written anew. A name already taken asks Replace or Cancel, as the engines would keep both. Replace
    /// renames the item there out of the way and the moved one into its place in one write, which the engine makes
    /// whole or not at all, and only then deletes the item put aside: if that fails, it stays in the archive under
    /// the name it was given, and the user is told. The archive is listed again after each rename, and a new path it
    /// does not show is reported: rar answers "Done" and renames nothing for a name the archive no longer holds.
    static func move(_ request: Move, password: String?, host: NSWindow?, completion: @escaping (Bool, String?) -> Void) {
        let info = request.info, folder = request.folder
        let pairs = movePairs(request.names, into: folder)
        guard !pairs.isEmpty else { completion(true, password); return }
        if let problem = moveProblem(info: info, pairs: pairs, into: folder) {
            Dialogs.error(loc.t("move_failed_title"), problem)
            completion(false, password); return
        }
        if info.kind == .rar, !RarTools.ensureAvailable() { completion(false, password); return }
        var pw = password
        if info.headersEncrypted, pw == nil {
            guard let entered = Dialogs.askPassword(archiveName: name(info.path)) else { completion(false, nil); return }
            pw = entered
        }
        let paths = allPaths(of: info.entries)
        let taken = pairs.map(\.to).filter(paths.contains)
        guard let first = taken.first else { rename(pairs, info: info, password: pw, host: host, completion: completion); return }
        var question = Question(topic: .question)
        question.title = loc.t("move_replace_title", name(first), folder.isEmpty ? name(info.path) : name(folder))
        question.message = loc.t("move_replace_message")
        question.buttons = [loc.t("overwrite_replace"), loc.t("cancel")]
        guard Dialogs.ask(question).button == 0 else { completion(false, pw); return }
        let aside = taken.map { (from: $0, to: setAside($0, among: paths)) }
        rename(aside + pairs, info: info, password: pw, host: host) { ok, moved in
            guard ok else { completion(false, moved); return }
            deleteReplaced(info, aside.map(\.to), moved, host) { deleted, password in
                if !deleted {
                    Dialogs.error(loc.t("move_failed_title"), loc.t("move_replaced_kept", aside.map(\.to).joined(separator: ", ")))
                }
                completion(true, password ?? moved)
            }
        }
    }

    /// A path beside `path` for the item a move replaces, until it is deleted: ".<name>.replaced-<code>".
    private static func setAside(_ path: String, among paths: Set<String>) -> String {
        let folder = (path as NSString).deletingLastPathComponent
        var candidate: String
        repeat {
            let hidden = ".\(name(path)).replaced-\(UUID().uuidString.prefix(8))"
            candidate = folder.isEmpty ? hidden : folder + "/" + hidden
        } while paths.contains(candidate)
        return candidate
    }

    /// Each item's path and its path in `folder`, for the items not there already.
    static func movePairs(_ names: [String], into folder: String) -> [(from: String, to: String)] {
        names.filter { ($0 as NSString).deletingLastPathComponent != folder }.map { item in
            (item, folder.isEmpty ? name(item) : folder + "/" + name(item))
        }
    }

    /// Why the move cannot be made, checked before anything is written; nil when it can.
    private static func moveProblem(info: ArchiveInfo, pairs: [(from: String, to: String)], into folder: String) -> String? {
        if !info.supportsModification {
            return loc.t(info.tarCompressed ? "move_tar_compressed_unsupported" : "move_split_unsupported")
        }
        if let inside = pairs.first(where: { folder == $0.from || folder.hasPrefix($0.from + "/") }) {
            return loc.t("move_into_itself", name(inside.from))
        }
        var seen = Set<String>()
        if let twice = pairs.first(where: { !seen.insert($0.to).inserted }) { return loc.t("move_same_name", name(twice.to)) }
        if info.kind == .rar, let part = rarPattern(in: pairs.flatMap { [$0.from, $0.to] }) {
            return loc.t("rar_wildcard_move", part)
        }
        let size = (try? FileManager.default.attributesOfItem(atPath: info.path)[.size] as? Int64) ?? 0
        if let free = freeBytes((info.path as NSString).deletingLastPathComponent), free < size {
            let format = { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
            return loc.t("move_no_space", format(size), format(free))
        }
        return nil
    }

    /// Every path in the archive, the folders its names imply as well as those it lists.
    static func allPaths(of entries: [ArchiveEntry]) -> Set<String> {
        var paths = Set<String>()
        for entry in entries {
            var path = entry.name.hasSuffix("/") ? String(entry.name.dropLast()) : entry.name
            while !path.isEmpty, paths.insert(path).inserted { path = (path as NSString).deletingLastPathComponent }
        }
        return paths
    }

    private static func rename(_ pairs: [(from: String, to: String)], info: ArchiveInfo, password: String?, host: NSWindow?,
                               completion: @escaping (Bool, String?) -> Void) {
        let progress = OperationProgress(action: "progress_moving", archive: info.path)
        let finish: (RarResult) -> Void = { result in
            if result.cancelled { completion(false, password); return }
            if result.wrongPassword {
                guard let next = Ops.password(after: password, archive: info.path) else { completion(false, password); return }
                rename(pairs, info: info, password: next, host: host, completion: completion)
                return
            }
            if !result.ok {
                Dialogs.error(loc.t("move_failed_title"), result.errorSummary, details: result.output)
                completion(false, password); return
            }
            guard case .ok(let after) = ArchiveReader.list(info.path, password: password),
                  case let paths = allPaths(of: after.entries), pairs.allSatisfy({ paths.contains($0.to) })
            else {
                Dialogs.error(loc.t("move_failed_title"), loc.t("move_not_done"))
                completion(false, password); return
            }
            completion(true, password)
        }
        switch info.kind {
        case .rar:
            guard let list = try? RarRunner.nameList(pairs.flatMap { [$0.from, $0.to] }) else {
                Dialogs.error(loc.t("move_failed_title"), loc.t("unknown_error"))
                completion(false, password); return
            }
            // rar asks for the password of an archive whose names are encrypted, which runRar gives it on its input
            let args = ["rn", "-y", "-scfl", "--", info.path, list.argument]
            runRar(progress, args: args, password: password, cwd: (info.path as NSString).deletingLastPathComponent, host: host) { result in
                try? FileManager.default.removeItem(atPath: list.folder)
                finish(result)
            }
        case .other:
            runJob(progress, operation: .rename(archive: info.path, pairs: pairs, password: password), host: host, completion: finish)
        }
    }
}
