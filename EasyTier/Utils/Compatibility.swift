import SwiftUI

#if os(iOS)
    let ToolbarLeading = ToolbarItemPlacement.topBarLeading
    let ToolbarTrailing = ToolbarItemPlacement.topBarTrailing
#else
    let ToolbarLeading = ToolbarItemPlacement.navigation
    let ToolbarTrailing = ToolbarItemPlacement.primaryAction
#endif

extension View {
    func decimalKeyboardType() -> some View {
#if os(iOS)
        return self.keyboardType(.decimalPad)
#else
        return self
#endif
    }
    
    func numberKeyboardType() -> some View {
#if os(iOS)
        return self.keyboardType(.numberPad)
#else
        return self
#endif
    }
    
    func adaptiveNavigationBarTitleInline() -> some View {
#if os(iOS)
        return self.navigationBarTitleDisplayMode(.inline)
#else
        return self
#endif
    }
    
    func adaptiveNoTextInputAutocapitalization() -> some View {
#if os(iOS)
        return self.textInputAutocapitalization(.never)
#else
        return self
#endif
    }

    @ViewBuilder
    func adaptiveToolbarLabelStyle(padding: CGFloat) -> some View {
        if #available(iOS 27.1, macOS 27.1, *) {
            modifier(VerticalBarAwareLabelStyle(padding: padding))
        } else {
            self.labelStyle(.titleAndIcon).padding(padding)
        }
    }
}

@available(iOS 27.1, macOS 27.1, *)
private struct VerticalBarAwareLabelStyle: ViewModifier {
    @Environment(\.toolbarVerticalEdge) private var toolbarVerticalEdge
    let padding: CGFloat

    func body(content: Content) -> some View {
        if toolbarVerticalEdge != nil {
            content.labelStyle(.iconOnly)
        } else {
            content.labelStyle(.titleAndIcon).padding(padding)
        }
    }
}

extension ToolbarContent {
    /// Prefers placing the item in the vertical bar (e.g. on iPhone Duo) when one is present.
    @ToolbarContentBuilder
    func adaptiveVerticalPreferred() -> some ToolbarContent {
#if os(iOS)
        if #available(iOS 27.1, *) {
            self.axisBehavior(.verticalPreferred)
        } else {
            self
        }
#else
        self
#endif
    }
}

// MARK: - iOS 15 compatibility shims
// The minimum deployment target is iOS 15.0 (for TrollStore jailbreak devices
// that cannot upgrade past 15.x / 16.x). The following wrappers provide the
// iOS 16+ SwiftUI APIs used throughout the app, with reasonable fallbacks.

/// `NavigationStack` replacement; falls back to `NavigationView` on iOS 15.
struct CompatNavigationStack<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
#if os(iOS)
        if #available(iOS 16.0, *) {
            NavigationStack { content }
        } else {
            NavigationView { content }
        }
#else
        NavigationStack { content }
#endif
    }
}

/// `LabeledContent` replacement built from plain HStack, works on all versions
/// while keeping localized label keys.
struct CompatLabeledContent<Content: View>: View {
    private let labelKey: LocalizedStringKey
    private let content: () -> Content

    init(_ labelKey: LocalizedStringKey, @ViewBuilder content: @escaping () -> Content) {
        self.labelKey = labelKey
        self.content = content
    }

    init<S: StringProtocol>(_ label: S, @ViewBuilder content: @escaping () -> Content) {
        self.init(LocalizedStringKey(String(label)), content: content)
    }

    init<S: StringProtocol>(_ labelKey: LocalizedStringKey, value: S) where Content == Text {
        self.init(labelKey) { Text(value) }
    }

    init<S1: StringProtocol, S2: StringProtocol>(_ label: S1, value: S2) where Content == Text {
        self.init(LocalizedStringKey(String(label))) { Text(value) }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(labelKey)
            Spacer(minLength: 8)
            content()
                .multilineTextAlignment(.trailing)
        }
    }
}

extension Font {
    /// `Font.monospaced()` (iOS 16+) with a `monospacedDigit()` fallback.
    static func compatMono(_ base: Font) -> Font {
#if os(iOS)
        if #available(iOS 16.0, *) {
            return base.monospaced()
        } else {
            return base.monospacedDigit()
        }
#else
        return base.monospaced()
#endif
    }
}

extension View {
    /// `View.tint(_:)` (iOS 16+) with an `accentColor(_:)` fallback on iOS 15.
    @ViewBuilder
    func compatTint(_ color: Color) -> some View {
#if os(iOS)
        if #available(iOS 16.0, *) {
            self.tint(color)
        } else {
            self.accentColor(color)
        }
#else
        self.tint(color)
#endif
    }

    /// `View.textSelection(.enabled)` (iOS 16+); no-op on iOS 15.
    @ViewBuilder
    func compatTextSelection() -> some View {
#if os(iOS)
        if #available(iOS 16.0, *) {
            self.textSelection(.enabled)
        } else {
            self
        }
#else
        self
#endif
    }

    /// `View.scrollDismissesKeyboard(.immediately)` (iOS 16+); no-op on iOS 15.
    @ViewBuilder
    func compatScrollDismissesKeyboard() -> some View {
#if os(iOS)
        if #available(iOS 16.0, *) {
            self.scrollDismissesKeyboard(.immediately)
        } else {
            self
        }
#else
        self
#endif
    }

    /// `View.formStyle(.grouped)` (iOS 16+); on iOS 15 `Form` already renders
    /// with the grouped appearance, so this is a no-op there.
    @ViewBuilder
    func compatGroupedFormStyle() -> some View {
#if os(iOS)
        if #available(iOS 16.0, *) {
            self.formStyle(.grouped)
        } else {
            self
        }
#else
        self.formStyle(.grouped)
#endif
    }

    /// Resets SF Symbol variants (iOS 16+ environment key); no-op on iOS 15.
    @ViewBuilder
    func compatResetSymbolVariants() -> some View {
#if os(iOS)
        if #available(iOS 16.0, *) {
            self.environment(\.symbolVariants, .none)
        } else {
            self
        }
#else
        self
#endif
    }
}

