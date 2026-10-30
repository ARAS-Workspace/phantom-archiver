import AppKit

@MainActor
enum SettingsWindow {
    private(set) static var shown: Hosted<SettingsModel, SettingsView>?

    static func make(_ model: SettingsModel, localization: LocalizationManager = loc) -> Hosted<SettingsModel, SettingsView> {
        Hosted(model: model, spec: WindowSpec(chrome: .appKit(title: { loc in loc.t("prefs_title") })), localization: localization) {
            SettingsView(model: $0)
        }
    }

    static func show() {
        let host = shown ?? make(SettingsModel())
        shown = host
        host.model.reload()
        Dialogs.activate()
        if host.window?.isVisible == true { host.showWindow(nil) } else { host.present(.window) }
    }
}
