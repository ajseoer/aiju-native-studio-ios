import SwiftUI

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: s).scanHexInt64(&value)
        if s.count == 6 {
            self.init(
                .sRGB,
                red: Double((value >> 16) & 0xFF) / 255.0,
                green: Double((value >> 8) & 0xFF) / 255.0,
                blue: Double(value & 0xFF) / 255.0,
                opacity: 1.0
            )
        } else {
            self.init(.sRGB, red: 1, green: 1, blue: 1, opacity: 1)
        }
    }
}

enum AijuTheme {
    static let primary = Color(hex: "E0521F")
    static let primaryDark = Color(hex: "B83B12")
    static let primarySoft = Color(hex: "FFE4D6")
    static let bg = Color(hex: "F4F2ED")
    static let surface = Color(hex: "FFFDF8")
    static let chatBg = Color(hex: "F5EEE3")
    static let surfaceVariant = Color(hex: "F3ECE2")
    static let text = Color(hex: "221D18")
    static let textSecondary = Color(hex: "6B5E50")
    static let muted = Color(hex: "9A887B")
    static let line = Color(hex: "D8C8B6")
    static let green = Color(hex: "1F9D6B")
    static let greenSoft = Color(hex: "EAF8F2")
    static let teal = Color(hex: "0F6E6A")
    static let blue = Color(hex: "2563EB")
    static let infoBg = Color(hex: "F2F7FB")
    static let infoLine = Color(hex: "D8E8F5")
    static let infoText = Color(hex: "314F68")
}

struct AijuCardModifier: ViewModifier {
    var color: Color = AijuTheme.surface
    var radius: CGFloat = 18
    var borderColor: Color = AijuTheme.line.opacity(0.45)

    func body(content: Content) -> some View {
        content
            .background(color)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(borderColor, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.05), radius: 6, x: 0, y: 2)
    }
}

extension View {
    func aijuCard(color: Color = AijuTheme.surface, radius: CGFloat = 18, borderColor: Color = AijuTheme.line.opacity(0.45)) -> some View {
        modifier(AijuCardModifier(color: color, radius: radius, borderColor: borderColor))
    }
}

struct AijuPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                LinearGradient(
                    colors: [Color(hex: "FF7D35"), Color(hex: "E64A10")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(configuration.isPressed ? 0.82 : 1)
    }
}

struct AijuOutlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundColor(AijuTheme.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(AijuTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AijuTheme.line.opacity(0.8), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct ChoiceChipView: View {
    let label: String
    let selected: Bool
    var horizontalPadding: CGFloat = 12
    let onClick: () -> Void

    var body: some View {
        Button(action: onClick) {
            Text(label)
                .font(.system(size: 13, weight: selected ? .bold : .medium))
                .foregroundColor(selected ? AijuTheme.primary : AijuTheme.textSecondary)
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, 8)
                .background(selected ? AijuTheme.primarySoft : AijuTheme.surface)
                .overlay(
                    Capsule().stroke(selected ? AijuTheme.primary.opacity(0.45) : AijuTheme.line.opacity(0.7), lineWidth: 1)
                )
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct PickerBoxView: View {
    let selectedValue: String
    let options: [PickerOption]
    let onSelect: (String) -> Void

    private var selectedLabel: String {
        options.first(where: { $0.value == selectedValue })?.label ?? selectedValue
    }

    var body: some View {
        Menu {
            ForEach(options) { option in
                Button {
                    onSelect(option.value)
                } label: {
                    if option.value == selectedValue {
                        Label(option.label, systemImage: "checkmark")
                    } else {
                        Text(option.label)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(selectedLabel)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(AijuTheme.text)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(AijuTheme.textSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 11)
            .background(AijuTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(AijuTheme.line.opacity(0.85), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct AijuTextEditor: View {
    @Binding var text: String
    let placeholder: String
    var minHeight: CGFloat = 88
    var onChange: ((String) -> Void)? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(.system(size: 13))
                    .foregroundColor(AijuTheme.muted.opacity(0.8))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 13)
                    .allowsHitTesting(false)
            }
            TextEditor(text: Binding(get: { text }, set: { newValue in
                text = newValue
                onChange?(newValue)
            }))
            .font(.system(size: 13))
            .foregroundColor(AijuTheme.text)
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(minHeight: minHeight)
            .scrollContentBackground(.hidden)
            .background(Color.clear)
        }
        .background(AijuTheme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AijuTheme.line.opacity(0.85), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct AijuTextField: View {
    let title: String
    @Binding var text: String
    var isSecure: Bool = false

    var body: some View {
        Group {
            if isSecure {
                SecureField(title, text: $text)
            } else {
                TextField(title, text: $text)
            }
        }
        .font(.system(size: 14))
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(AijuTheme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AijuTheme.line.opacity(0.85), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct FlowLayout<Content: View>: View {
    let spacing: CGFloat
    let content: Content

    init(spacing: CGFloat = 8, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            content
        }
    }
}
