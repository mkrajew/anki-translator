import SwiftUI

/// Text with a highlighter stroke behind it, drawn from the left, line after line.
struct MarkedText: View {
    let text: String
    let isMarked: Bool
    @State private var hasAppeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ text: String, isMarked: Bool) {
        self.text = text
        self.isMarked = isMarked
    }

    var body: some View {
        Text(text)
            .foregroundStyle(isMarked ? ModernPalette.markedText : ModernPalette.text)
            .textRenderer(MarkerRenderer(progress: isMarked && hasAppeared ? 1 : 0, color: ModernPalette.marker))
            .animation(reduceMotion ? nil : .smooth(duration: 0.45), value: isMarked)
            .onAppear {
                guard !hasAppeared else { return }
                if reduceMotion {
                    hasAppeared = true
                } else {
                    withAnimation(.smooth(duration: 0.5).delay(0.25)) { hasAppeared = true }
                }
            }
    }
}

nonisolated private struct MarkerRenderer: TextRenderer {
    var progress: Double
    let color: Color

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var displayPadding: EdgeInsets { EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let lineCount = Double(layout.count)
        for (index, line) in layout.enumerated() {
            let part = min(max(progress * lineCount - Double(index), 0), 1)
            if part > 0 {
                let bounds = line.typographicBounds.rect
                let overhang = min(bounds.height * 0.12, 8)
                var stroke = bounds.insetBy(dx: -overhang, dy: bounds.height * 0.05)
                stroke.size.width *= part
                context.fill(Path(roundedRect: stroke, cornerRadius: bounds.height * 0.12), with: .color(color))
            }
            context.draw(line)
        }
    }
}
