import SwiftUI

extension Color {
    init(hex: UInt, opacity: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: opacity
        )
    }
}

enum CinemaTheme {
    static let bg = Color(hex: 0x000000)
    static let surface = Color(hex: 0x0E0E12)
    static let card = Color(hex: 0x16161C)
    static let cardHi = Color(hex: 0x22222B)
    static let border = Color(hex: 0x2A2A35)
    static let hot = Color(hex: 0xE50914)
    static let pink = Color(hex: 0xFF3B47)
    static let gold = Color(hex: 0xF5C518)
    static let text = Color.white
    static let dim = Color(hex: 0xB3B3C2)
    static let muted = Color(hex: 0x828294)
}

struct CinemaArtwork: View {
    let urlString: String
    var cornerRadius: CGFloat = 9

    var body: some View {
        Color(hex: 0x16161C)
            .overlay(
                Group {
                    if let url = URL(string: urlString), !urlString.isEmpty {
                        AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                            switch phase {
                            case .success(let image):
                                image.resizable().scaledToFill()
                            case .failure:
                                Image("dusk").resizable().scaledToFill()
                            default:
                                Image("dusk").resizable().scaledToFill().opacity(0.35)
                            }
                        }
                    } else {
                        Image("dusk").resizable().scaledToFill()
                    }
                }
            )
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(cornerRadius > 0 ? 0.10 : 0.0), lineWidth: 0.6)
            )
    }
}

struct ProviderPill: View {
    let provider: StreamingProvider

    var body: some View {
        Text(provider.shortName.uppercased())
            .font(.system(size: 10, weight: .bold))
            .tracking(0.6)
            .foregroundColor(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color(hex: provider.brandHex))
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

struct MetaBadge: View {
    let text: String
    var foreground: Color = .white
    var background: Color = CinemaTheme.card

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(Color.white.opacity(0.14), lineWidth: 0.6)
            )
    }
}

struct ProgressStrip: View {
    let percent: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.white.opacity(0.32))
                Rectangle().fill(CinemaTheme.hot)
                    .frame(width: max(4, geo.size.width * min(1, max(0, percent))))
            }
        }
        .frame(height: 3.5)
    }
}

struct WhitePlayButton: View {
    let title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "play.fill").font(.system(size: 15, weight: .bold))
                Text(title).font(.system(size: 15, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundColor(.black)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct GlassActionButton: View {
    let title: String
    let systemImage: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: systemImage).font(.system(size: 15, weight: .semibold))
                Text(title).font(.system(size: 15, weight: .semibold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Color(hex: 0x1C1C24, opacity: 0.72))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Color.white.opacity(0.24), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }
}
