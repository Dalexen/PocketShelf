import SwiftUI

// Liquid Glass on macOS 26 and later, with the closest native look before it.
// The sidebar, toolbar and search field adopt it by themselves.
extension View {
    @ViewBuilder
    func glassPanel(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26, *) {
            glassEffect(.regular, in: shape)
        } else if #available(macOS 12, *) {
            background(.regularMaterial, in: shape)
        } else {
            background(shape.fill(Color(NSColor.controlBackgroundColor)))
        }
    }

    @ViewBuilder
    func primaryButton() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glassProminent)
        } else if #available(macOS 12, *) {
            buttonStyle(.borderedProminent)
        } else {
            self
        }
    }

    @ViewBuilder
    func secondaryButton() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glass) } else { self }
    }

    @ViewBuilder
    func searchField(_ prompt: String, text: Binding<String>, onSubmit: @escaping () -> Void = {}) -> some View {
        if #available(macOS 12, *) {
            searchable(text: text, prompt: Text(prompt)).onSubmit(of: .search, onSubmit)
        } else {
            toolbar {
                ToolbarItem {
                    TextField(prompt, text: text, onCommit: onSubmit)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .frame(width: 220)
                }
            }
        }
    }
}

/// An icon, title and message for screens with nothing to list.
struct EmptyState<Actions: View>: View {
    let title: String
    let symbol: String
    let message: String
    let actions: Actions

    init(_ title: String, symbol: String, message: String = "", @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.symbol = symbol
        self.message = message
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 40)).foregroundColor(.secondary)
                .accessibilityHidden(true)
            Text(title).font(.title2.bold())
            if !message.isEmpty {
                Text(message).foregroundColor(.secondary).multilineTextAlignment(.center)
            }
            actions.padding(.top, 6)
        }
        .frame(maxWidth: 380)
        .padding()
    }
}

extension EmptyState where Actions == EmptyView {
    init(_ title: String, symbol: String, message: String = "") {
        self.init(title, symbol: symbol, message: message) { EmptyView() }
    }
}

/// A small borderless button that shows only its symbol.
struct IconButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { Label(title, systemImage: symbol) }
            .labelStyle(IconOnlyLabelStyle())
            .buttonStyle(BorderlessButtonStyle())
            .help(title)
    }
}
