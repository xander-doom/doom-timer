import SwiftUI

/// Shown on the finish screen after every 15th workout (US App Store only, like the Ko-fi row in Settings).
struct DonationPrompt: View {
    let completedCount: Int
    var onClose: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Color.black.opacity(0.7)
                .ignoresSafeArea()
                .onTapGesture { onClose() }

            VStack(spacing: 18) {
                Image("KofiLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 56, height: 56)
                    .accessibilityHidden(true)

                Text("You've completed \(completedCount) workouts with Doom Timer!")
                    .font(.title3.weight(.bold))
                    .multilineTextAlignment(.center)

                VStack(spacing: 10) {
                    Text("If you find Doom Timer helpful, please consider donating! This app is free, but keeping it on the App Store isn't. Help me keep it available!")
                    Text("Thanks for using Doom Timer!")
                }
                .font(.subheadline)
                .foregroundStyle(PhasePalette.muted)
                .multilineTextAlignment(.center)

                Button {
                    openURL(SupportLink.url)
                    onClose()
                } label: {
                    Text("Support on Ko-fi")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(PhasePalette.color("work")))
                }
                .padding(.top, 4)

                HStack {
                    Button("Don't ask me again") {
                        Milestones.donationOptedOut = true
                        onClose()
                    }
                    .foregroundStyle(PhasePalette.muted)
                    Spacer()
                    Button("Maybe later") { onClose() }
                        .foregroundStyle(.white)
                        .fontWeight(.semibold)
                }
                .font(.subheadline)
            }
            .padding(24)
            .background(RoundedRectangle(cornerRadius: 24).fill(Color(hex: 0x111113)))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Color(hex: 0x27272A)))
            .frame(maxWidth: 440)
            .padding(.horizontal, 28)
            .foregroundStyle(.white)
        }
        .transition(.opacity)
    }
}
