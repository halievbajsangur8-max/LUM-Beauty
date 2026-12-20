import LumeCore
import PhotosUI
import SwiftUI

struct Welcome: View {
    var finish: () -> Void
    @State private var page = 0
    let titles: [LocalizedStringKey] = ["Your portrait studio", "Keep the original", "Private by design"]
    let details: [LocalizedStringKey] = [
        "Shape light and color with 32 looks.", "Revisit edits and export a separate copy.",
        "Your media stays on this device.",
    ]
    var body: some View {
        VStack {
            HStack {
                Spacer()
                Button("Skip", action: finish).accessibilityIdentifier("intro.skip")
            }
            TabView(selection: $page) {
                ForEach(titles.indices, id: \.self) { i in
                    VStack(spacing: 18) {
                        if i == 0 {
                            Image("Emblem").resizable().scaledToFit().frame(maxHeight: 230)
                        } else {
                            Image(systemName: i == 1 ? "square.stack.3d.up" : "lock.shield")
                                .font(.system(size: 86, weight: .thin)).foregroundStyle(Color.accentColor)
                        }
                        Text(titles[i]).font(.system(.largeTitle, design: .serif))
                        Text(details[i]).foregroundStyle(.secondary)
                    }.padding(.bottom, 46).multilineTextAlignment(.center).tag(i)
                }
            }.tabViewStyle(.page)
            Button("Continue") {
                if page == 2 { finish() } else { withAnimation { page += 1 } }
            }.buttonStyle(StudioAction())
        }.padding(24).tint(Color.primary).background(Color("Canvas").ignoresSafeArea())
    }
}

struct HomeView: View {
    @EnvironmentObject var library: Library
    @EnvironmentObject var store: Membership
    @StateObject private var imports = ImportModel()
    @State private var paywall = false
    @State private var settings = false
    @State private var camera = false
    @State private var capture: (Incoming, Recipe)?
    @State private var pendingDelete: Project?
    @State private var selectImage = false
    @State private var batchOpen = false
    @State private var chooseBatchStyle = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text(verbatim: "LUMÉ").font(.system(.largeTitle, design: .serif)).tracking(5)
                        .accessibilityIdentifier("studio.title")
                    Spacer()
                    Button {
                        paywall = true
                    } label: {
                        Label("Premium", systemImage: store.premium ? "checkmark.seal.fill" : "crown")
                            .font(.caption.bold()).padding(10).background(
                                Color.accentColor.opacity(0.24), in: Capsule())
                    }
                    Button {
                        settings = true
                    } label: {
                        Image(systemName: "gearshape").frame(width: 38, height: 44)
                    }
                    .accessibilityLabel("Settings")
                }
                Button {
                    camera = true
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        LinearGradient(
                            colors: [Color(red: 0.23, green: 0.19, blue: 0.15), .black], startPoint: .topLeading,
                            endPoint: .bottomTrailing)
                        Image("Emblem").resizable().scaledToFit().frame(height: 184).frame(
                            maxWidth: .infinity, alignment: .trailing)
                        Label("Beauty Camera", systemImage: "camera").font(.system(.title2, design: .serif))
                            .foregroundStyle(.white).padding(20).shadow(radius: 6)
                    }.frame(height: 193).clipShape(RoundedRectangle(cornerRadius: 30))
                }
                PhotosPicker(
                    selection: $imports.photos, maxSelectionCount: 1, matching: .images,
                    preferredItemEncoding: .current
                ) {
                    Label("Open photo", systemImage: "photo")
                }.buttonStyle(StudioAction()).accessibilityIdentifier("studio.open")
                HStack {
                    PhotosPicker(selection: $imports.movie, matching: .videos, preferredItemEncoding: .current) {
                        Label("Video", systemImage: "film").frame(maxWidth: .infinity)
                    }
                    PhotosPicker(selection: $imports.quick, matching: .images, preferredItemEncoding: .current) {
                        Label("Auto", systemImage: "wand.and.stars").frame(maxWidth: .infinity)
                    }
                    Button {
                        if !store.premium { paywall = true } else { chooseBatchStyle = true }
                    } label: {
                        Label("Batch", systemImage: "square.stack").frame(maxWidth: .infinity)
                    }
                }.buttonStyle(.bordered).controlSize(.large)
                if !library.favorites.isEmpty || !library.profiles.isEmpty {
                    styles
                }
                if !library.projects.isEmpty {
                    Text("Recent projects").font(.system(.title2, design: .serif))
                    ForEach(library.projects) { project in
                        HStack {
                            Button {
                                library.current = project
                            } label: {
                                HStack {
                                    ProjectThumbnail(project: project)
                                    VStack(alignment: .leading) {
                                        Text(project.video ? "Video" : "Photo").font(.headline)
                                        Text(project.created, format: .dateTime.day().month().hour().minute())
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }.contentShape(Rectangle())
                            }
                            Button(role: .destructive) {
                                pendingDelete = project
                            } label: {
                                Image(systemName: "trash").frame(width: 44, height: 44)
                            }.accessibilityLabel("Delete")
                        }
                    }
                }
            }.padding(20).frame(maxWidth: 620)
        }
        .background(Color("Canvas").ignoresSafeArea()).tint(Color.primary)
        .disabled(library.busy)
        .overlay {
            if library.busy {
                VStack {
                    ProgressView()
                    Text("\(imports.progress)")
                    Button("Cancel") { imports.job?.cancel() }
                }
                .padding(32).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
            }
        }
        .task { await library.reload() }
        .onChange(of: imports.photos) { _, _ in open() }
        .onChange(of: imports.quick) { _, _ in open() }
        .onChange(of: imports.movie) { _, _ in open() }
        .onChange(of: imports.batch) { _, _ in open() }
        .photosPicker(
            isPresented: $selectImage, selection: $imports.photos, maxSelectionCount: 1, matching: .images,
            preferredItemEncoding: .current
        )
        .photosPicker(
            isPresented: $batchOpen, selection: $imports.batch, maxSelectionCount: 20, matching: .images,
            preferredItemEncoding: .current
        )
        .confirmationDialog("Batch", isPresented: $chooseBatchStyle) {
            Button("Auto") {
                imports.style = Recipe()
                batchOpen = true
            }
            ForEach(library.profiles.keys.sorted(), id: \.self) { key in
                Button(key) {
                    imports.style = library.profiles[key] ?? Recipe()
                    batchOpen = true
                }
            }
        } message: {
            Text("Save up to 20 edited copies to Photos")
        }
        .confirmationDialog(
            "Delete project?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { item in
            Button("Delete", role: .destructive) { library.remove(item) }
        }
        .sheet(isPresented: $paywall) { Paywall() }
        .sheet(isPresented: $settings) { Preferences() }
        .fullScreenCover(
            isPresented: $camera,
            onDismiss: {
                if let capture {
                    self.capture = nil
                    Task { await library.add(capture.0, recipe: capture.1) }
                }
            }
        ) { CameraView { capture = ($0, $1) } }
        .fullScreenCover(item: $library.current, onDismiss: { Task { await library.reload() } }) { Editor($0) }
        .studioAlert($library.error)
        .sensoryFeedback(.selection, trigger: library.current?.id)
    }

    private func open() { imports.open(library, premium: store.premium) }

    var styles: some View {
        VStack(alignment: .leading) {
            Text("Favorites & profiles").font(.system(.title2, design: .serif))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    ForEach(library.favorites.sorted(), id: \.self) { name in
                        Button(name) {
                            if !store.premium && Look.all.contains(where: { $0.name == name && $0.premium }) {
                                paywall = true
                            } else {
                                imports.style = Recipe()
                                imports.style.look = name
                                selectImage = true
                            }
                        }
                    }
                    ForEach(library.profiles.keys.sorted(), id: \.self) { key in
                        Button(key) {
                            if store.premium {
                                imports.style = library.profiles[key] ?? Recipe()
                                selectImage = true
                            } else {
                                paywall = true
                            }
                        }
                    }
                }.buttonStyle(.bordered)
            }
        }
    }
}
