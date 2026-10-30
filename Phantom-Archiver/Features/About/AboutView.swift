import AppKit
import SwiftUI

/// @witness AboutTests.testWhatAboutSaysReachesTheScreen
/// @witness AboutTests.testAboutDrawsTheLanguageChosenWhileItIsOpen
/// @witness PreviewCatalogTests.testEveryEntryDrawsInBothLanguagesAndSchemesAndFollowsASwitch
struct AboutView: View {
    @Environment(LocalizationManager.self) private var loc
    let model: AboutModel

    var body: some View {
        VStack(spacing: 6) {
            Image(nsImage: NSApp.applicationIconImage ?? NSImage()).resizable().frame(width: 96, height: 96)
            ForEach(Array(model.lines(loc).enumerated()), id: \.offset) { row($0.element) }
            Button(action: model.showLicences) { Text(loc.t("about_licences")) }.padding(.top, 8)
        }
        .padding(24)
        .frame(width: 340)
    }

    @ViewBuilder
    private func row(_ line: AboutLine) -> some View {
        switch line {
        case .name(let name):
            Text(verbatim: name).font(.title2.bold())
        case .detail(let text):
            Text(verbatim: text).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        case .link(let title, _):
            Button { model.open(line) } label: { Text(verbatim: title) }.buttonStyle(.link)
        case let .notice(notice, link, _):
            VStack(spacing: 2) {
                Text(verbatim: notice).font(.caption)
                Button { model.open(line) } label: { Text(verbatim: link) }.buttonStyle(.link).font(.caption)
            }
            .padding(.top, 10)
        case .source(let title, _):
            Button { model.open(line) } label: { Text(verbatim: title) }.buttonStyle(.link).font(.caption)
        }
    }
}

// MARK: - Previews

#if DEBUG
#Preview("About — Light") { PreviewCatalog.preview("About", .light) }
#Preview("About — Dark") { PreviewCatalog.preview("About", .dark) }
#Preview("About — Turkish") { PreviewCatalog.preview("About", .turkish) }
#endif
