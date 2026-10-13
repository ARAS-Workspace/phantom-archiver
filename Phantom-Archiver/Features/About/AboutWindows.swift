import AppKit

/// The About and Licences windows: one of each, made the first time it is shown. Shown again, an open window comes
/// forward where it is.
@MainActor
enum AboutWindows {
    private(set) static var about: Hosted<AboutModel, AboutView>?
    private(set) static var licences: Hosted<LicencesModel, LicencesView>?

    static func showAbout() {
        let host = about ?? Hosted(
            model: AboutModel(identity: .bundled, openPage: Dialogs.openInBrowser, showLicence: showLicences),
            spec: WindowSpec(chrome: .appKit(title: { loc in loc.t("menu_about", AppInfo.name) }))
        ) { AboutView(model: $0) }
        about = host
        show(host)
    }

    static func showLicences(_ document: LicenceDocument) {
        let host = licences ?? Hosted(
            model: LicencesModel(texts: LicencesModel.bundled()),
            spec: WindowSpec(chrome: .appKit(title: { loc in loc.t("licences_title") }),
                             style: [.titled, .closable, .miniaturizable, .resizable],
                             sizing: .resizable(min: NSSize(width: 480, height: 320), initial: NSSize(width: 640, height: 520)))
        ) { LicencesView(model: $0) }
        licences = host
        host.model.selection = document
        show(host)
    }

    private static func show(_ host: HostWindow) {
        Dialogs.activate()
        if host.window?.isVisible == true { host.showWindow(nil) } else { host.present(.window) }
    }
}
