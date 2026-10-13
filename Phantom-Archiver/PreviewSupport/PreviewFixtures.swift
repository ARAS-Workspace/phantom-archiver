#if DEBUG
import Foundation

/// The values previews are built from, written out here: nothing is read from the bundle, the disk, the network or
/// the defaults, so a preview draws the same in the canvas and in a test.
@MainActor
enum PreviewFixtures {
    static let identity = AboutIdentity(
        name: "Phantom-Archiver", version: "1.0.0 (7)", copyright: "\u{A9} 2026 R\u{131}za Emre ARAS",
        repository: AppDelegate.repository, sevenZipNotice: "7-Zip Copyright (C) 1999-2026 Igor Pavlov.")

    static func aboutModel() -> AboutModel {
        AboutModel(identity: identity, openPage: { _ in }, showLicence: { _ in })
    }

    /// Short stand-ins for the four texts, on the app's own licence.
    static func licencesModel() -> LicencesModel {
        LicencesModel(texts: [
            .app: """
                MIT License

                Copyright (c) 2026 R\u{131}za Emre ARAS

                Permission is hereby granted, free of charge, to any person obtaining a copy
                of this software and associated documentation files (the "Software").
                """,
            .thirdParty: """
                THIRD PARTY LICENSES

                The box in the app icon is the "Package" emoji of Microsoft's Fluent Emoji (MIT).
                """,
            .sevenZip: """
                7-Zip Copyright (C) 1999-2026 Igor Pavlov.

                unRAR license restriction
                """,
            .lgpl: """
                GNU LESSER GENERAL PUBLIC LICENSE
                Version 2.1, February 1999
                """,
        ])
    }

    /// An operation on a clock of its own, which `run` moves on.
    private static func progress(_ action: String, _ archive: String, run: (OperationProgress, () -> Void) -> Void) -> OperationProgress {
        var clock = Date(timeIntervalSince1970: 1_000_000)
        let progress = OperationProgress(action: action, archive: archive) { clock }
        run(progress) { clock += 45 }
        return progress
    }

    private static let photos = ["DCIM/2025/07/IMG_2038.HEIC", "DCIM/2025/07/IMG_2039.HEIC", "DCIM/2025/07/IMG_2040.MOV",
                                 "DCIM/2025/07/IMG_2041.HEIC"]

    /// 7-Zip counting bytes, 45 s in.
    static func extracting() -> OperationProgress {
        progress("progress_extracting", "/Previews/Fotoğraflar 2025.zip") { progress, pass in
            for photo in photos { progress.reached(item: photo) }
            pass()
            progress.reached(done: 1_288_490_188, of: 3_113_851_290)
        }
    }

    /// rar printing a percentage, 45 s in.
    static func compressingWithRar() -> OperationProgress {
        progress("progress_compressing", "/Previews/Projeler.rar") { progress, pass in
            progress.reached(item: "Projeler/Bütçe 2026.numbers")
            pass()
            progress.reached(percent: 42)
        }
    }

    static func preparing() -> OperationProgress {
        progress("progress_testing", "/Previews/Yedek.7z") { _, _ in }
    }

    /// Create Archive's form for `path` in `format`, with the RAR tool there or not, its choices saved in the previews'
    /// own suite.
    static func form(_ path: String, _ format: ArchiveFormat, items: Int = 3, rar: Bool = true,
                     _ change: (CompressFormModel) -> Void = { _ in }) -> CompressFormModel {
        var options = CompressOptions(archivePath: path)
        options.format = format
        let store = PrefsStore(defaults: PreviewEnvironment.defaults) { rar }
        let model = CompressFormModel(options: options, itemCount: items, store: store) { rar }
        change(model)
        return model
    }

    /// Settings with the RAR tool at `rarVersion` or none, on the previews' own suite and a language manager of its
    /// own, which the canvas's language replaces in the environment; the tool's buttons do nothing.
    static func settings(rarVersion: String?) -> SettingsModel {
        let tool = RarToolService(isInstalled: { rarVersion != nil }, version: { rarVersion }, install: {}, remove: {})
        return SettingsModel(store: PrefsStore(defaults: PreviewEnvironment.defaults) { rarVersion != nil },
                             localization: .preview(.en), tool: tool, showAssociations: {})
    }

    static func cancelling() -> OperationProgress {
        let progress = extracting()
        progress.cancel()
        return progress
    }
}
#endif
