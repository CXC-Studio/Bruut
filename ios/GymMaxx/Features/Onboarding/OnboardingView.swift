import SwiftUI

/// First run only. The launch screen stays plain black; the brand moment is here.
struct OnboardingView: View {
    let done: () -> Void
    @State private var shown = Motion.uiTesting

    var body: some View {
        ZStack {
            Sprint.bg.ignoresSafeArea()
            VStack(spacing: Space.g4) {
                HStack(spacing: 0) {
                    ForEach(Array("BRUUT".enumerated()), id: \.offset) { i, c in
                        Text(String(c))
                            .font(.display(64))
                            .foregroundStyle(i == 2 || i == 3 ? Sprint.coral : Color.white)
                            .opacity(shown ? 1 : 0)
                            .offset(y: shown ? 0 : 24)
                            .animation(.spring(duration: 0.55, bounce: 0.2).delay(Double(i) * 0.06), value: shown)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Bruut")
                Text("Train, eat and recover from one place.")
                    .tSub()
                    .opacity(shown ? 1 : 0)
                    .animation(.easeOut(duration: 0.4).delay(0.55), value: shown)
            }
            VStack {
                Spacer()
                Button("Get started", action: done)
                    .buttonStyle(.sprint())
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown ? 0 : 16)
                    .animation(.spring(duration: 0.5, bounce: 0).delay(0.8), value: shown)
                    .accessibilityIdentifier("getStarted")
            }
            .padding(.horizontal, Space.g4)
            .padding(.bottom, Space.g6)
        }
        .onAppear { shown = true }
    }
}
