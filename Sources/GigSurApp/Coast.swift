import SwiftUI
import AppKit

/// Big Sur motif: the green ridge and the Pacific waves from the app icon (Resources/brand/GigSur-1024.png),
/// lifted off the tile by scripts/make_coast_layers.swift into two transparent layers.
enum Coast {
    static let ridgeGreen = Color(red: 0x00 / 255, green: 0x93 / 255, blue: 0x33 / 255)
    static let sea = Color(red: 0x0A / 255, green: 0x8C / 255, blue: 0xDC / 255)      // Pacific blue
    static let ridge = layer("coast-ridge")
    static let waves = layer("coast-waves")
    static var aspect: CGFloat {
        guard let s = ridge?.size, s.height > 0 else { return 857.0 / 665.0 }
        return s.width / s.height
    }
    private static func layer(_ name: String) -> NSImage? {
        Bundle.main.url(forResource: name, withExtension: "png").flatMap(NSImage.init(contentsOf:))
    }
}

/// The coastline mark. While `rolling`, the waves drift in toward the ridge and back (still with Reduce Motion).
struct CoastView: View {
    var rolling = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let r = Coast.ridge { Image(nsImage: r).resizable().interpolation(.high) }
                if rolling && !reduceMotion {
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: scenePhase != .active)) { t in
                        let phase = t.date.timeIntervalSinceReferenceDate * 2 * .pi / 2.6
                        waves.offset(x: geo.size.width * 0.035 * sin(phase),
                                     y: -geo.size.height * 0.03 * sin(phase))
                    }
                } else {
                    waves
                }
            }
        }
        .aspectRatio(Coast.aspect, contentMode: .fit)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var waves: some View {
        if let w = Coast.waves { Image(nsImage: w).resizable().interpolation(.high) }
    }
}
