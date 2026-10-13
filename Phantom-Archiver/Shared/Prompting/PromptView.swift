import AppKit
import SwiftUI

/// The question window's content, laid out as macOS lays out an alert: the icon above, the title and the message in the
/// middle, what the question adds, and the buttons beneath, side by side up to two, the first on the right, and one
/// above another from three, the first on top.
struct PromptView: View {
    @Environment(LocalizationManager.self) private var loc
    @Bindable var model: PromptModel

    var body: some View {
        VStack(spacing: 10) {
            icon
            Text(model.title.read(loc)).font(.headline).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            let message = model.message.read(loc)
            if !message.isEmpty {
                Text(message).font(.callout).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            if !model.choices.isEmpty { choices }
            if model.asksPassword { password }
            if let details = model.details { DetailsText(details: details) }
            if let suppression = model.suppression {
                Toggle(suppression.read(loc), isOn: $model.suppressed).frame(maxWidth: .infinity, alignment: .leading)
            }
            buttons.padding(.top, 6)
        }
        .padding(20)
        .frame(width: model.details == nil ? 340 : 420)
    }

    @ViewBuilder
    private var icon: some View {
        switch model.icon {
        case .app: Image(nsImage: NSApp.applicationIconImage ?? NSImage()).resizable().frame(width: 64, height: 64)
        case .caution: Image(nsImage: NSImage(named: NSImage.cautionName) ?? NSImage()).resizable().frame(width: 64, height: 64)
        case .lock: Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(.secondary).frame(width: 64, height: 64)
        }
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(model.choices.indices, id: \.self) { index in
                let choice = model.choices[index]
                VStack(alignment: .leading, spacing: 1) {
                    Toggle(choice.title.read(loc), isOn: $model.chosen[index])
                    Text(choice.detail.read(loc)).font(.caption).foregroundStyle(choice.warns ? .orange : .secondary)
                        .fixedSize(horizontal: false, vertical: true).padding(.leading, 20)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The window puts its first text field, the password's, ready to type in.
    private var password: some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if model.showsPassword {
                    TextField(loc.t("password_field"), text: $model.password)
                } else {
                    SecureField(loc.t("password_field"), text: $model.password)
                }
            }
            Toggle(loc.t("password_show"), isOn: $model.showsPassword).font(.callout)
        }
    }

    @ViewBuilder
    private var buttons: some View {
        if model.buttons.count <= 2 {
            HStack { ForEach(model.buttons.indices.reversed(), id: \.self, content: button) }
        } else {
            VStack { ForEach(model.buttons.indices, id: \.self, content: button) }
        }
    }

    /// Return presses the first button and Esc the one named Cancel.
    @ViewBuilder
    private func button(_ index: Int) -> some View {
        let button = Button(role: index == 0 && model.destructive ? .destructive : nil) { model.press(index) } label: {
            Text(model.buttons[index].read(loc)).frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        // The role alone leaves the default button blue: red says what it destroys, as an alert's does
        .tint(index == 0 && model.destructive ? .red : nil)
        if index == 0 {
            button.keyboardShortcut(.defaultAction)
        } else if index == model.cancelButton {
            button.keyboardShortcut(.cancelAction)
        } else {
            button
        }
    }
}

/// An error's whole output, in a box of its own that scrolls, its text selectable.
private struct DetailsText: View {
    let details: String

    var body: some View {
        ScrollView {
            Text(verbatim: details).font(.system(size: 10, design: .monospaced)).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding(6)
        }
        .frame(height: 140)
        .background(Color(nsColor: .textBackgroundColor))
        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(nsColor: .separatorColor)))
    }
}

// MARK: - Previews

#if DEBUG
#Preview("Question delete — Light") { PreviewCatalog.preview("Question delete", .light) }
#Preview("Question delete — Dark") { PreviewCatalog.preview("Question delete", .dark) }
#Preview("Question delete — Turkish") { PreviewCatalog.preview("Question delete", .turkish) }
#Preview("Question associations — Light") { PreviewCatalog.preview("Question associations", .light) }
#Preview("Question associations — Dark") { PreviewCatalog.preview("Question associations", .dark) }
#Preview("Question associations — Turkish") { PreviewCatalog.preview("Question associations", .turkish) }
#Preview("Question not again — Light") { PreviewCatalog.preview("Question not again", .light) }
#Preview("Question not again — Dark") { PreviewCatalog.preview("Question not again", .dark) }
#Preview("Question not again — Turkish") { PreviewCatalog.preview("Question not again", .turkish) }
#Preview("Question update — Light") { PreviewCatalog.preview("Question update", .light) }
#Preview("Question update — Dark") { PreviewCatalog.preview("Question update", .dark) }
#Preview("Question update — Turkish") { PreviewCatalog.preview("Question update", .turkish) }
#Preview("Error with details — Light") { PreviewCatalog.preview("Error with details", .light) }
#Preview("Error with details — Dark") { PreviewCatalog.preview("Error with details", .dark) }
#Preview("Error with details — Turkish") { PreviewCatalog.preview("Error with details", .turkish) }
#Preview("Information — Light") { PreviewCatalog.preview("Information", .light) }
#Preview("Information — Dark") { PreviewCatalog.preview("Information", .dark) }
#Preview("Information — Turkish") { PreviewCatalog.preview("Information", .turkish) }
#Preview("Password — Light") { PreviewCatalog.preview("Password", .light) }
#Preview("Password — Dark") { PreviewCatalog.preview("Password", .dark) }
#Preview("Password — Turkish") { PreviewCatalog.preview("Password", .turkish) }
#Preview("Overwrite — Light") { PreviewCatalog.preview("Overwrite", .light) }
#Preview("Overwrite — Dark") { PreviewCatalog.preview("Overwrite", .dark) }
#Preview("Overwrite — Turkish") { PreviewCatalog.preview("Overwrite", .turkish) }
#endif
