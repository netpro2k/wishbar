import SwiftUI

enum Theme {
    static let accent = Color(red: 1.0, green: 0.32, blue: 0.52)
    static let gold = Color(red: 1.0, green: 0.78, blue: 0.25)
    static let barGradient = LinearGradient(colors: [accent, Color(red: 1.0, green: 0.55, blue: 0.35)],
                                            startPoint: .bottom, endPoint: .top)
    static let barGradientHorizontal = LinearGradient(colors: [accent, Color(red: 1.0, green: 0.62, blue: 0.35)],
                                                      startPoint: .leading, endPoint: .trailing)
}

enum Format {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        return f
    }()

    static func number(_ n: Int) -> String { formatter.string(from: NSNumber(value: n)) ?? "\(n)" }
}
