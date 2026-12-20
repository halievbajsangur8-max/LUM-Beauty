import SwiftUI

struct StudioAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(Color(red: 16 / 255, green: 16 / 255, blue: 19 / 255))
            .background(Color.accentColor, in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
