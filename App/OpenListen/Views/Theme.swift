import SwiftUI

/// The app's look: warm cream behind white cards, honey for what you can tap, and a dark, glowing Bee
/// screen. Shared pieces live here so the tabs stay in step.

/// Cream with a soft honey glow in the corner (dark: near-black with the same glow).
struct WarmBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            LinearGradient(
                colors: scheme == .dark
                    ? [Color(red: 0.07, green: 0.065, blue: 0.06), Color(red: 0.04, green: 0.04, blue: 0.04)]
                    : [Color(red: 1.0, green: 0.965, blue: 0.91), Color(red: 0.975, green: 0.965, blue: 0.95)],
                startPoint: .top, endPoint: .bottom
            )
            RadialGradient(colors: [Color.honey.opacity(scheme == .dark ? 0.16 : 0.22), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

/// The Bee screen's backdrop: graphite, lit warm from where the Bee sits and from the lower corner.
struct GlowBackground: View {
    var glow: Color

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.09, green: 0.085, blue: 0.08), Color(red: 0.03, green: 0.03, blue: 0.03)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [glow.opacity(0.28), .clear], center: UnitPoint(x: 0.5, y: 0.28), startRadius: 10, endRadius: 300)
            RadialGradient(colors: [Color.honey.opacity(0.14), .clear], center: .bottomLeading, startRadius: 0, endRadius: 360)
        }
        .ignoresSafeArea()
        .animation(.smooth(duration: 0.8), value: glow)
    }
}

extension View {
    /// A list of separate white cards on the warm background.
    func cardList() -> some View {
        listStyle(.insetGrouped)
            .listRowSpacing(10)
            .scrollContentBackground(.hidden)
            .background(WarmBackground())
    }

    /// The warm background behind a list or form whose rows keep their usual grouping.
    func warmBackground() -> some View {
        scrollContentBackground(.hidden).background(WarmBackground())
    }

    /// A row that sits straight on the background, not in a card.
    func bareRow() -> some View {
        listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            .listRowSeparator(.hidden)
    }
}

/// A filter chip: honey when chosen, white otherwise.
struct Chip: View {
    var title: String
    var count: Int? = nil
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(selected ? Color.black.opacity(0.12) : Color.red))
                        .foregroundStyle(selected ? Color.black : Color.white)
                }
            }
            .font(.subheadline.weight(selected ? .semibold : .regular))
            .foregroundStyle(selected ? Color.black : Color.primary)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(
                Capsule().fill(selected ? AnyShapeStyle(Color.honey) : AnyShapeStyle(.background))
            )
            .overlay(Capsule().strokeBorder(Color.primary.opacity(selected ? 0 : 0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A row of chips that scrolls sideways.
struct ChipBar<Value: Hashable>: View {
    var options: [(value: Value, title: String, count: Int?)]
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(options, id: \.value) { option in
                    Chip(title: option.title, count: option.count, selected: selection == option.value) {
                        withAnimation(.snappy) { selection = option.value }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
        }
    }
}

/// A symbol on a tinted rounded square, like the conversation icons.
struct IconTile: View {
    var symbol: String
    var tint: Color
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(tint.opacity(0.14)))
            .accessibilityHidden(true)
    }
}

/// The honey call to action, with dark text, as on the Bee screen.
struct HoneyButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.black)
            .background(
                Capsule().fill(LinearGradient(colors: [Color(red: 1.0, green: 0.82, blue: 0.2), Color(red: 0.98, green: 0.7, blue: 0.05)],
                                              startPoint: .top, endPoint: .bottom))
            )
            .shadow(color: Color.honey.opacity(0.45), radius: 14, y: 4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.snappy, value: configuration.isPressed)
    }
}

/// The quieter choice next to it: glass with light text.
struct GlassCapsuleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .background(Capsule().fill(.white.opacity(0.08)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.16)))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy, value: configuration.isPressed)
    }
}
