import SwiftUI

struct AnimatedAppBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color(colorScheme == .dark
                    ? UIColor(red: 0.018, green: 0.018, blue: 0.026, alpha: 1)
                    : UIColor(red: 0.955, green: 0.955, blue: 0.965, alpha: 1))

                if reduceMotion {
                    backgroundSweep(proxy: proxy, progress: 0.32)
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                        let elapsed = timeline.date.timeIntervalSinceReferenceDate
                        let progress = (elapsed.truncatingRemainder(dividingBy: 8.0) / 8.0)
                        backgroundSweep(proxy: proxy, progress: progress)
                    }
                }
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func backgroundSweep(proxy: GeometryProxy, progress: Double) -> some View {
        let travel = proxy.size.width + 180
        let reverseTravel = proxy.size.height + 220
        let phaseA = progress
        let phaseB = 1.0 - progress
        let rayOpacity = colorScheme == .dark ? 0.30 : 0.14

        ZStack {
            beam(width: 4, height: proxy.size.height * 1.65,
                 x: -120 + travel * phaseA,
                 y: proxy.size.height * 0.12,
                 angle: -28, opacity: rayOpacity)

            beam(width: 3, height: proxy.size.height * 1.55,
                 x: proxy.size.width + 120 - travel * phaseB,
                 y: proxy.size.height * 0.18,
                 angle: 28, opacity: rayOpacity * 0.82)

            beam(width: 3, height: proxy.size.width * 1.45,
                 x: proxy.size.width * 0.28,
                 y: -170 + reverseTravel * phaseA,
                 angle: 62, opacity: rayOpacity * 0.65)

            beam(width: 3, height: proxy.size.width * 1.35,
                 x: proxy.size.width * 0.72,
                 y: proxy.size.height + 170 - reverseTravel * phaseB,
                 angle: -62, opacity: rayOpacity * 0.72)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func beam(width: CGFloat, height: CGFloat, x: CGFloat, y: CGFloat,
                       angle: Double, opacity: Double) -> some View {
        LinearGradient(
            colors: [
                .clear,
                Color.white.opacity(opacity * 0.24),
                AppTheme.accent.opacity(opacity),
                Color.white.opacity(opacity * 0.18),
                .clear
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
        .frame(width: width, height: height)
        .rotationEffect(.degrees(angle))
        .offset(x: x, y: y)
        .blur(radius: 0.8)
    }
}

enum AppTheme {
    static let accent = Color(
        uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(red: 1.00, green: 0.64, blue: 0.42, alpha: 1.00)
                : UIColor(red: 0.85, green: 0.42, blue: 0.20, alpha: 1.00)
        }
    )
    static let pageBackground = Color(uiColor: .systemBackground)
    static let consoleBackground = Color(uiColor: .secondarySystemBackground)
    static let pageInset: CGFloat = 16
    static let rowIconSize: CGFloat = 17
    static let rowIconFrame: CGFloat = 28
    static let fileRowIconSize: CGFloat = 17
    static let fileRowIconFrame: CGFloat = 30
    static let fileRowHeight: CGFloat = 60
    static let appIconSize: CGFloat = 32
    static let emptyIconSize: CGFloat = 30
    static let selectionIconSize: CGFloat = 18
    static let contentCardCornerRadius: CGFloat = 20
    static let contentCardInset: CGFloat = 16
    static let contentCardPadding: CGFloat = 16
}

struct AppCardBorder: View {
    var body: some View {
        RoundedRectangle(
            cornerRadius: AppTheme.contentCardCornerRadius,
            style: .continuous
        )
        .strokeBorder(
            Color(uiColor: .separator).opacity(0.22),
            lineWidth: 0.5
        )
        .accessibilityHidden(true)
    }
}

struct AppRowIcon: View {
    let systemName: String
    var tint: Color = AppTheme.accent
    var symbolSize: CGFloat = AppTheme.rowIconSize
    var frameSize: CGFloat = AppTheme.rowIconFrame

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(tint.opacity(0.12))
            Image(systemName: systemName)
                .font(.system(size: symbolSize, weight: .medium))
                .foregroundStyle(tint)
        }
        .frame(width: frameSize, height: frameSize)
        .accessibilityHidden(true)
    }
}

struct AppSearchField: View {
    @Binding var text: String
    let prompt: String
    let clearLabel: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(prompt, text: $text)
                .font(.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clearLabel)
            }
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 36)
        .background(
            Color(uiColor: .secondarySystemFill),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .padding(.horizontal, AppTheme.pageInset)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

struct AppLogo: View {
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let icon = UIImage(named: "HoangXuanTuLogo")
                ?? UIImage(named: "AppIcon60x60")
                ?? Bundle.main.path(forResource: "AppIcon60x60@2x", ofType: "png").flatMap(UIImage.init(contentsOfFile:))
                ?? UIImage(named: "AppIcon") {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "slider.horizontal.3")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(AppTheme.accent)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .accessibilityHidden(true)
    }
}
