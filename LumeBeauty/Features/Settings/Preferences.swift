import StoreKit
import SwiftUI

struct Preferences: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var library: Library
    @EnvironmentObject var store: Membership
    @AppStorage("theme") var theme = 0
    @State var manage = false
    @State var message: String?
    @State var confirm = false

    var body: some View {
        NavigationStack {
            Form {
                Picker("Appearance", selection: $theme) {
                    Text("System").tag(0)
                    Text("Light").tag(1)
                    Text("Dark").tag(2)
                }
                Section("Profiles") {
                    ForEach(library.profiles.keys.sorted(), id: \.self) { key in
                        Button(role: .destructive) {
                            library.profiles[key] = nil
                        } label: {
                            Label(key, systemImage: "trash")
                        }
                    }
                    Button("Clear temporary files") {
                        do {
                            try Scratch.clean()
                            message = String(localized: "Done")
                        } catch { message = error.localizedDescription }
                    }
                    Button("Delete all projects", role: .destructive) { confirm = true }
                }
                Button("Manage subscription") { manage = true }
                LegalLinks()
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Permissions", destination: url)
                }
            }
            .navigationTitle("Settings")
            .toolbar { Button("Done") { dismiss() } }
            .manageSubscriptionsSheet(isPresented: $manage)
            .confirmationDialog("Delete all projects?", isPresented: $confirm) {
                Button("Delete", role: .destructive) {
                    for item in library.projects { library.remove(item) }
                }
            }
            .studioAlert($message)
        }
    }
}

struct LegalLinks: View {
    var body: some View {
        Group {
            NavigationLink("Privacy Policy") {
                ScrollView {
                    Text(
                        "Processing is local. The app keeps copies of selected media and edit history on your device. Face landmarks are used in memory. Delete projects in Settings. Photos saved to your library remain there. Apple handles purchases and may download selected iCloud originals."
                    )
                    .padding()
                }.navigationTitle("Privacy Policy")
            }
            Link(
                "Terms of Use",
                destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
        }
    }
}
