import CoreText
import RatasKit
import SwiftUI

// The look's typeface, its colours as SwiftUI's, and the stepped shape everything is cut to.
// See "The panels" in docs/cycling-app.md. The numbers themselves are in RatasKit's Look.swift.

/// Saira, from the one file in Fonts that has both its weights and its widths.
/// It is under the SIL Open Font License, which is beside it.
enum LookFont {
    /// The width of the big numbers: Saira Semi Condensed.
    static let semiCondensed = 87.5

    // The descriptor is made once and never changed.
    nonisolated(unsafe) private static let file: CTFontDescriptor? = {
        guard let url = Bundle.main.url(forResource: "Saira", withExtension: "ttf") else { return nil }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        let found = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor]
        return found?.first
    }()

    // The names of the font's two axes, as the four letters "wght" and "wdth" read as a number.
    private static let weightAxis = 0x7767_6874
    private static let widthAxis = 0x7764_7468

    /// Saira at a weight from 100 to 900 and a width from 50 to 125. Without the file it is the system's font.
    static func font(_ size: Double, weight: Double = 600, width: Double = 100) -> Font {
        guard let file else {
            return .system(size: size, weight: weight >= 700 ? .bold : .semibold)
                .width(width < 100 ? .condensed : .standard)
        }
        let weighted = CTFontDescriptorCreateCopyWithVariation(file, weightAxis as CFNumber, CGFloat(weight))
        let both = CTFontDescriptorCreateCopyWithVariation(weighted, widthAxis as CFNumber, CGFloat(width))
        return Font(CTFontCreateWithFontDescriptor(both, CGFloat(size), nil))
    }
}

extension Color {
    init(_ color: VoxelColor, opacity: Double = 1) {
        let c = color.srgb
        self.init(.sRGB, red: Double(c.x), green: Double(c.y), blue: Double(c.z), opacity: opacity)
    }

    /// The fill of a dark panel: the ground colour, with the world showing through a little.
    static let panel = Color(LookColor.ground, opacity: LookColor.panelOpacity)
    static let quiet = Color(LookColor.quiet)
    static let ink = Color(LookColor.ground)
}

/// A rectangle with its corners cut in steps. Nothing in the look is rounded.
struct Stepped: Shape {
    var corners = SteppedCorners.panel

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let outline = corners.outline(width: Double(rect.width), height: Double(rect.height))
        guard let first = outline.first else { return path }
        path.move(to: CGPoint(x: rect.minX + CGFloat(first.x), y: rect.minY + CGFloat(first.y)))
        for point in outline.dropFirst() {
            path.addLine(to: CGPoint(x: rect.minX + CGFloat(point.x), y: rect.minY + CGFloat(point.y)))
        }
        path.closeSubpath()
        return path
    }
}

@MainActor
extension Text {
    /// Words and small figures: Saira, on one line, with digits of one width.
    func words(_ size: Double, weight: Double = 600, color: Color = .white) -> some View {
        font(LookFont.font(size, weight: weight))
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }

    /// A big number: Saira Semi Condensed at 700, set tight, in a line lower than the type.
    func number(_ type: LookType, color: Color = .white) -> some View {
        font(LookFont.font(type.size, weight: 700, width: LookFont.semiCondensed))
            .monospacedDigit()
            .tracking(CGFloat(type.tracking))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .frame(height: CGFloat(type.line ?? type.size))
    }
}

/// A panel: its content, padded, on a stepped fill.
struct PanelBox<Content: View>: View {
    var padding: LookPadding
    var width: Double?
    var fill = Color.panel
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(EdgeInsets(
                top: CGFloat(padding.top), leading: CGFloat(padding.sides),
                bottom: CGFloat(padding.bottom), trailing: CGFloat(padding.sides)))
            .frame(width: width.map { CGFloat($0) }, alignment: .leading)
            .background(fill, in: Stepped())
            // A figure too long for the panel is cut at its edge and does not lie over the world.
            .clipShape(Stepped())
    }
}

/// The zone, as a small label in the zone's colour.
struct ZoneChip: View {
    var zone: PowerZone
    var sizes: RideSizes

    var body: some View {
        Text(zone.name)
            .words(sizes.chip, weight: 700, color: .ink)
            .padding(.horizontal, CGFloat(sizes.chipPadding.x))
            .padding(.vertical, CGFloat(sizes.chipPadding.y))
            .background(Color(zone.color), in: Stepped(corners: .chip))
    }
}

/// A block of a bar: flat colour with a lighter top edge.
struct LookBlock: View {
    var color: Color
    var edge: Double
    var edgeOpacity = LookColor.edgeOpacity

    var body: some View {
        Rectangle()
            .fill(color)
            .overlay(alignment: .top) {
                Rectangle().fill(Color.white.opacity(edgeOpacity)).frame(height: CGFloat(edge))
            }
    }
}
