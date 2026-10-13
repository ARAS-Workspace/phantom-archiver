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
}
#endif
