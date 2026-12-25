import SwiftUI

enum Theme {
    static let ground = Color(red: 0.961, green: 0.957, blue: 0.941)   // #F5F4F0
    static let ink = Color(red: 0.114, green: 0.141, blue: 0.200)      // #1D2433
    static let muted = Color(red: 0.361, green: 0.384, blue: 0.439)    // #5C6270
    static let thread = Color(red: 0.722, green: 0.220, blue: 0.122)   // #B8381F
    static let coral = Color(red: 0.94, green: 0.54, blue: 0.43)
    static let threadSoft = Color(red: 0.984, green: 0.890, blue: 0.859)
    static let sage = Color(red: 0.243, green: 0.361, blue: 0.267)     // #3E5C44
    static let sageSoft = Color(red: 0.890, green: 0.925, blue: 0.890)
    static let blue = Color(red: 0.184, green: 0.365, blue: 0.659)     // #2F5DA8
    static let card = Color.white
    static let line = Color(red: 0.855, green: 0.847, blue: 0.820)

    static func color(for kind: LogKind) -> Color {
        switch kind {
        case .sewn: return thread
        case .found: return blue
        case .done: return sage
        }
    }

    static func title(_ size: CGFloat = 30) -> Font { .system(size: size, weight: .bold, design: .rounded) }
}

struct CardStyle: ViewModifier {
    var padding: CGFloat = 16
    var radius: CGFloat = 22
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension View {
    func card(padding: CGFloat = 16, radius: CGFloat = 22) -> some View {
        modifier(CardStyle(padding: padding, radius: radius))
    }
}

struct Chip: View {
    let label: String
    let selected: Bool
    var tint: Color = Theme.ink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16)
                .frame(minHeight: 38)
                .foregroundStyle(selected ? .white : Theme.ink)
                .background(selected ? tint : .white, in: Capsule())
                .overlay(Capsule().stroke(selected ? tint : Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Shows a stored photo, or a tinted placeholder with an icon.
struct PhotoTile: View {
    let data: Data?
    var symbol: String = "camera"
    var tint: Color = Theme.sageSoft
    var radius: CGFloat = 14
    var maxSide = 800

    var body: some View {
        // The photo is an overlay so that it is cropped to the tile instead of growing over its neighbours.
        tint.overlay {
            if let data, let image = ImageUtil.thumbnail(data, maxSide: maxSide) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: symbol)
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(Theme.muted)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension Double {
    /// 1.5 → "1,5"
    var meters: String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "lv_LV")
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 1
        return f.string(from: NSNumber(value: self)) ?? String(self)
    }
}

enum LV {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "lv_LV")
        c.firstWeekday = 2
        return c
    }()

    static func format(_ date: Date, _ template: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "lv_LV")
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: date)
    }

    /// A day for headings and lists: "Piektdiena, 25. decembris". Days of another year get the year too.
    static func day(_ date: Date, _ template: String, now: Date = Date()) -> String {
        let sameYear = calendar.isDate(date, equalTo: now, toGranularity: .year)
        let text = format(date, sameYear ? template : "y" + template)
        // Only the first letter: Latvian month names are not capitalised.
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    static let monthNames = ["Janvāris", "Februāris", "Marts", "Aprīlis", "Maijs", "Jūnijs",
                             "Jūlijs", "Augusts", "Septembris", "Oktobris", "Novembris", "Decembris"]
    static let monthGenitive = ["janvāra", "februāra", "marta", "aprīļa", "maija", "jūnija",
                                "jūlija", "augusta", "septembra", "oktobra", "novembra", "decembra"]
}
