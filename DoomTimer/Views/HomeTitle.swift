import SwiftUI

/// Home screen title: wide-tracked heavy caps, DOOM in red.
struct HomeTitle: View {
    var body: some View {
        (Text("DOOM").foregroundStyle(PhasePalette.color("work")) + Text(" TIMER").foregroundStyle(.white))
            .font(.system(size: 20, weight: .heavy))
            .tracking(5)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel("Doom Timer")
    }
}
