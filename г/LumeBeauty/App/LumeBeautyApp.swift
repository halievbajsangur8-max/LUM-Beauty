import CoreImage
import SwiftUI

@main
struct LumeBeautyApp: App {
    @StateObject private var store = Membership()
    @StateObject private var library = Library()
    @Environment(\.scenePhase) private var phase
    @AppStorage("introComplete") private var complete = false
    @AppStorage("theme") private var theme = 0

    var body: some Scene {
        WindowGroup {
            Group {
                if complete { HomeView() } else { Welcome { withAnimation { complete = true } } }
            }
            .environmentObject(store)
            .environmentObject(library)
            .preferredColorScheme(theme == 0 ? nil : theme == 1 ? .light : .dark)
            .task(id: phase) { if phase == .active { await store.refresh() } }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
            ) { _ in
                StudioEngine.context.clearCaches()
            }
        }
    }
}

extension View {
    func studioAlert(_ message: Binding<String?>) -> some View {
        alert(
            "LUMÉ Beauty",
            isPresented: Binding(
                get: { message.wrappedValue != nil },
                set: { if !$0 { message.wrappedValue = nil } })
        ) {
            Button("OK", role: .cancel) { message.wrappedValue = nil }
        } message: {
            Text(verbatim: message.wrappedValue ?? "")
        }
    }
}
