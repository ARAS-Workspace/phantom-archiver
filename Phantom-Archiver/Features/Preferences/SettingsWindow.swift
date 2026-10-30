import AppKit

@MainActor
enum SettingsWindow {
    private(set) static var shown: HostedAppKit<SettingsModel>?

    static func make(_ model: SettingsModel, localization: LocalizationManager = loc) -> HostedAppKit<SettingsModel> {
        HostedAppKit(model: model, spec: WindowSpec(chrome: .appKit(title: { loc in loc.t("prefs_title") })), localization: localization) {
            SettingsController(model: $0, localization: $1)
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
