import AppKit
import NataCleanCore
import SwiftUI

struct SpatialPalette {
    let colorScheme: ColorScheme

    var isDark: Bool { colorScheme == .dark }

    var outerGlassTint: Color {
        isDark
            ? Color(red: 0.08, green: 0.09, blue: 0.13).opacity(0.56)
            : Color(white: 0.96).opacity(0.32)
    }

    var outerGlassSecondaryTint: Color {
        isDark
            ? Color(red: 0.12, green: 0.14, blue: 0.20).opacity(0.38)
            : Color(white: 0.88).opacity(0.24)
    }

    var innerCardFill: Color {
        isDark
            ? Color.white.opacity(0.10)
            : Color.white.opacity(0.56)
    }

    var innerCardHoverFill: Color {
        isDark
            ? Color.white.opacity(0.14)
            : Color.white.opacity(0.68)
    }

    var innerSubCardFill: Color {
        isDark
            ? Color.white.opacity(0.08)
            : Color.white.opacity(0.42)
    }

    var subtleWellFill: Color {
        isDark
            ? Color.black.opacity(0.22)
            : Color.black.opacity(0.06)
    }

    var primaryInk: Color {
        isDark ? Color.white.opacity(0.95) : Color(white: 0.10)
    }

    var secondaryInk: Color {
        isDark ? Color.white.opacity(0.68) : Color(white: 0.28)
    }

    var tertiaryInk: Color {
        isDark ? Color.white.opacity(0.45) : Color(white: 0.44)
    }

    var activePillFill: Color {
        isDark ? Color.white.opacity(0.92) : Color.white
    }

    var activePillInk: Color {
        Color(white: 0.10)
    }

    var rimGradient: LinearGradient {
        LinearGradient(
            colors: isDark
                ? [Color.white.opacity(0.32), Color.white.opacity(0.10), Color.white.opacity(0.20)]
                : [Color.white.opacity(0.82), Color.white.opacity(0.26), Color.white.opacity(0.55)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var cardRimGradient: LinearGradient {
        LinearGradient(
            colors: isDark
                ? [Color.white.opacity(0.24), Color.white.opacity(0.07), Color.white.opacity(0.14)]
                : [Color.white.opacity(0.84), Color.white.opacity(0.32), Color.white.opacity(0.58)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var hairline: Color {
        isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
    }

    var shadowColor: Color {
        isDark ? Color.black.opacity(0.45) : Color.black.opacity(0.18)
    }

    var cardShadowColor: Color {
        isDark ? Color.black.opacity(0.28) : Color.black.opacity(0.08)
    }

    var spatialGreen: Color { Color(red: 0.20, green: 0.78, blue: 0.35) } // #34C759
    var spatialBlue: Color { Color(red: 0.18, green: 0.56, blue: 0.98) }
    var spatialCyan: Color { Color(red: 0.14, green: 0.72, blue: 0.88) }
    var spatialOrange: Color { Color(red: 0.98, green: 0.58, blue: 0.14) }
    var spatialRed: Color { Color(red: 0.96, green: 0.30, blue: 0.34) }
}

final class MaskedVisualEffectView: NSVisualEffectView {
    var maskCornerRadius: CGFloat = 24 {
        didSet {
            if abs(oldValue - maskCornerRadius) > 0.5 {
                needsMaskRefresh = true
                needsLayout = true
            }
        }
    }

    var isCapsuleMask: Bool = false {
        didSet {
            if oldValue != isCapsuleMask {
                needsMaskRefresh = true
                needsLayout = true
            }
        }
    }

    private var lastMaskSize: CGSize = .zero
    private var needsMaskRefresh = true

    override func layout() {
        super.layout()
        let size = bounds.size
        guard size.width > 1, size.height > 1 else { return }

        let radius = isCapsuleMask ? (min(size.width, size.height) / 2.0) : min(maskCornerRadius, min(size.width, size.height) / 2.0)
        wantsLayer = true
        layer?.cornerRadius = radius
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true

        if needsMaskRefresh || lastMaskSize != size {
            lastMaskSize = size
            needsMaskRefresh = false
            maskImage = Self.makeRoundedMaskImage(size: size, cornerRadius: radius)
        }
    }

    private static func makeRoundedMaskImage(size: CGSize, cornerRadius: CGFloat) -> NSImage {
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.clear.setFill()
            rect.fill()
            let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
            NSColor.black.setFill()
            path.fill()
            return true
        }
        return image
    }
}

struct SpatialVisualEffectView: NSViewRepresentable {
    var colorScheme: ColorScheme
    var cornerRadius: CGFloat = 26
    var isCapsule: Bool = false
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> MaskedVisualEffectView {
        let view = MaskedVisualEffectView()
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.maskCornerRadius = cornerRadius
        view.isCapsuleMask = isCapsule
        view.appearance = NSAppearance(named: colorScheme == .dark ? .darkAqua : .aqua)
        return view
    }

    func updateNSView(_ nsView: MaskedVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = .behindWindow
        nsView.state = .active
        nsView.maskCornerRadius = cornerRadius
        nsView.isCapsuleMask = isCapsule
        let targetName: NSAppearance.Name = colorScheme == .dark ? .darkAqua : .aqua
        if nsView.appearance?.name != targetName {
            nsView.appearance = NSAppearance(named: targetName)
        }
    }
}

struct SpatialGlassShellModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat
    var isCapsule: Bool
    var showShadow: Bool

    func body(content: Content) -> some View {
        let palette = SpatialPalette(colorScheme: colorScheme)

        Group {
            if isCapsule {
                capsuleBody(content: content, palette: palette)
            } else {
                roundedBody(content: content, palette: palette)
            }
        }
        .shadow(
            color: showShadow ? palette.shadowColor : .clear,
            radius: showShadow ? 24 : 0,
            x: 0,
            y: showShadow ? 12 : 0
        )
    }

    private func capsuleBody(content: Content, palette: SpatialPalette) -> some View {
        let shape = Capsule(style: .continuous)
        return content
            .background {
                ZStack {
                    SpatialVisualEffectView(
                        colorScheme: colorScheme,
                        cornerRadius: cornerRadius,
                        isCapsule: true,
                        material: .hudWindow
                    )

                    shape
                        .fill(
                            LinearGradient(
                                colors: [palette.outerGlassTint, palette.outerGlassSecondaryTint],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
                .clipShape(shape)
            }
            .overlay {
                shape
                    .strokeBorder(palette.rimGradient, lineWidth: 1.1)
            }
    }

    private func roundedBody(content: Content, palette: SpatialPalette) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content
            .background {
                ZStack {
                    SpatialVisualEffectView(
                        colorScheme: colorScheme,
                        cornerRadius: cornerRadius,
                        isCapsule: false,
                        material: .hudWindow
                    )

                    shape
                        .fill(
                            LinearGradient(
                                colors: [palette.outerGlassTint, palette.outerGlassSecondaryTint],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
                .clipShape(shape)
            }
            .overlay {
                shape
                    .strokeBorder(palette.rimGradient, lineWidth: 1.1)
            }
    }
}

struct SpatialGlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat
    var isSubCard: Bool

    func body(content: Content) -> some View {
        let palette = SpatialPalette(colorScheme: colorScheme)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        content
            .background {
                shape
                    .fill(isSubCard ? palette.innerSubCardFill : palette.innerCardFill)
            }
            .overlay {
                shape
                    .strokeBorder(palette.cardRimGradient, lineWidth: 0.9)
            }
            .shadow(color: isSubCard ? .clear : palette.cardShadowColor, radius: 10, x: 0, y: 4)
    }
}

extension View {
    func spatialGlassShell(cornerRadius: CGFloat = 28, isCapsule: Bool = false, showShadow: Bool = true) -> some View {
        modifier(SpatialGlassShellModifier(cornerRadius: cornerRadius, isCapsule: isCapsule, showShadow: showShadow))
    }

    func spatialGlassCard(cornerRadius: CGFloat = 22, isSubCard: Bool = false) -> some View {
        modifier(SpatialGlassCardModifier(cornerRadius: cornerRadius, isSubCard: isSubCard))
    }

    func spatialTextPrimary() -> some View {
        modifier(SpatialPrimaryInkModifier())
    }
}

private struct SpatialPrimaryInkModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    func body(content: Content) -> some View {
        content.foregroundStyle(SpatialPalette(colorScheme: colorScheme).primaryInk)
    }
}

struct SpatialGlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 22
    var padding: CGFloat = 16
    var isSubCard: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(padding)
            .spatialGlassCard(cornerRadius: cornerRadius, isSubCard: isSubCard)
    }
}

struct SpatialSwitchToggleStyle: ToggleStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    var activeColor: Color = Color(red: 0.20, green: 0.78, blue: 0.35)
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let palette = SpatialPalette(colorScheme: colorScheme)
        let width: CGFloat = compact ? 38 : 48
        let height: CGFloat = compact ? 22 : 28
        let knobSize: CGFloat = compact ? 18 : 22
        let travel: CGFloat = (width - knobSize) / 2 - 2.5

        HStack(spacing: 8) {
            configuration.label
            Button {
                withAnimation(.spring(response: 0.24, dampingFraction: 0.78)) {
                    configuration.isOn.toggle()
                }
            } label: {
                ZStack {
                    Capsule(style: .continuous)
                        .fill(configuration.isOn ? activeColor : palette.subtleWellFill)
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(
                                    configuration.isOn
                                        ? Color.white.opacity(0.35)
                                        : (palette.isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.10)),
                                    lineWidth: 0.8
                                )
                        )
                        .frame(width: width, height: height)

                    Circle()
                        .fill(Color.white)
                        .frame(width: knobSize, height: knobSize)
                        .shadow(color: Color.black.opacity(0.22), radius: 3, y: 1.5)
                        .offset(x: configuration.isOn ? travel : -travel)
                }
            }
            .buttonStyle(.plain)
            .opacity(isEnabled ? 1.0 : 0.5)
        }
    }
}

struct SpatialPillButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    enum Variant {
        case frosted
        case prominent
        case danger
        case solidWhite
    }

    var variant: Variant = .frosted
    var tint: Color? = nil

    func makeBody(configuration: Configuration) -> some View {
        let palette = SpatialPalette(colorScheme: colorScheme)

        let bg: Color = {
            switch variant {
            case .frosted:
                return palette.isDark ? Color.white.opacity(0.13) : Color.white.opacity(0.62)
            case .prominent:
                return tint ?? palette.spatialBlue
            case .danger:
                return palette.spatialRed
            case .solidWhite:
                return palette.activePillFill
            }
        }()

        let fg: Color = {
            switch variant {
            case .frosted:
                return palette.primaryInk
            case .prominent, .danger:
                return .white
            case .solidWhite:
                return palette.activePillInk
            }
        }()

        let border: Color = {
            switch variant {
            case .frosted:
                return palette.isDark ? Color.white.opacity(0.22) : Color.white.opacity(0.82)
            case .prominent, .danger:
                return Color.white.opacity(0.28)
            case .solidWhite:
                return Color.white.opacity(0.90)
            }
        }()

        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 13)
            .padding(.vertical, 6.5)
            .background(bg, in: Capsule(style: .continuous))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(border, lineWidth: 0.9)
            )
            .shadow(
                color: variant == .frosted ? palette.cardShadowColor : bg.opacity(0.26),
                radius: configuration.isPressed ? 2 : 6,
                y: configuration.isPressed ? 1 : 2
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(isEnabled ? (configuration.isPressed ? 0.88 : 1.0) : 0.45)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SpatialRingGauge: View {
    @Environment(\.colorScheme) private var colorScheme

    var fraction: Double
    var icon: String
    var tint: Color
    var size: CGFloat = 68
    var lineWidth: CGFloat = 6.5
    var title: String? = nil
    var valueText: String? = nil

    private var clampedFraction: Double {
        min(1.0, max(0.0, fraction))
    }

    var body: some View {
        let palette = SpatialPalette(colorScheme: colorScheme)

        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(palette.innerSubCardFill)

                Circle()
                    .stroke(palette.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: lineWidth)
                    .padding(lineWidth / 2)

                Circle()
                    .trim(from: 0, to: clampedFraction)
                    .stroke(
                        tint,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .padding(lineWidth / 2)
                    .animation(.spring(response: 0.5, dampingFraction: 0.85), value: clampedFraction)

                VStack(spacing: 1) {
                    Image(systemName: icon)
                        .font(.system(size: size * 0.25, weight: .semibold))
                        .foregroundStyle(palette.primaryInk)
                    if let valueText {
                        Text(valueText)
                            .font(.system(size: max(9, size * 0.15), weight: .bold))
                            .foregroundStyle(palette.secondaryInk)
                            .monospacedDigit()
                    }
                }
            }
            .frame(width: size, height: size)

            if let title {
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(palette.secondaryInk)
                    .lineLimit(1)
            }
        }
    }
}

struct SpatialSearchField: View {
    @Environment(\.colorScheme) private var colorScheme
    var placeholder: String
    @Binding var text: String

    var body: some View {
        let palette = SpatialPalette(colorScheme: colorScheme)

        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.secondaryInk)

            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.subheadline)
                .foregroundStyle(palette.primaryInk)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(palette.tertiaryInk)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(palette.subtleWellFill, in: Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.8)
        )
    }
}

struct SpatialEmptyState<Actions: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    var title: String
    var systemImage: String
    var description: String
    var iconTint: Color? = nil
    @ViewBuilder var actions: () -> Actions

    init(
        title: String,
        systemImage: String,
        description: String,
        iconTint: Color? = nil,
        @ViewBuilder actions: @escaping () -> Actions = { EmptyView() }
    ) {
        self.title = title
        self.systemImage = systemImage
        self.description = description
        self.iconTint = iconTint
        self.actions = actions
    }

    var body: some View {
        let palette = SpatialPalette(colorScheme: colorScheme)

        VStack {
            Spacer()
            SpatialGlassCard(cornerRadius: 26, padding: 28) {
                VStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill((iconTint ?? palette.spatialBlue).opacity(0.16))
                            .frame(width: 60, height: 60)
                        Image(systemName: systemImage)
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(iconTint ?? palette.spatialBlue)
                    }

                    Text(title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(palette.primaryInk)

                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(palette.secondaryInk)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)

                    actions()
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: 480)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}

struct SpatialTrafficLights: View {
    var onClose: () -> Void
    var onMinimize: () -> Void
    var onZoom: () -> Void
    @Bindable private var hoverModel = TrafficLightHoverState.shared

    var body: some View {
        HStack(spacing: 7) {
            dot(color: Color(red: 1.0, green: 0.37, blue: 0.34), symbol: "xmark", action: onClose)
            dot(color: Color(red: 1.0, green: 0.74, blue: 0.18), symbol: "minus", action: onMinimize)
            dot(color: Color(red: 0.15, green: 0.79, blue: 0.25), symbol: "plus", action: onZoom)
        }
        .onHover { hovering in
            hoverModel.isHovering = hovering
        }
    }

    private func dot(color: Color, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(color)
                    .frame(width: 12, height: 12)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.black.opacity(0.16), lineWidth: 0.5)
                    )
                if hoverModel.isHovering {
                    Image(systemName: symbol)
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.65))
                }
            }
        }
        .buttonStyle(.plain)
    }
}

@MainActor
@Observable
private final class TrafficLightHoverState {
    static let shared = TrafficLightHoverState()
    var isHovering = false
}
