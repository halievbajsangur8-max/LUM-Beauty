import AVFoundation
import AVKit
import LumeCore
import SwiftUI

enum Panel: String, CaseIterable {
    case light = "Adjust"
    case face = "Retouch"
    case looks = "Filters"
    case crop = "Crop"
    case video = "Video"
    case profiles = "Profiles"
}

struct Editor: View {
    @EnvironmentObject var library: Library
    @EnvironmentObject var store: Membership
    @Environment(\.dismiss) private var dismiss
    @StateObject var model: EditorModel
    @State var panel = Panel.light
    @State var tool = Tool.brightness
    @State var face = 0
    @State var prior: Recipe?
    @State var full = false
    @State var paywall = false
    @State var settings = false
    @State var profileName = ""
    @State var selectedGroup = ""
    var video: Bool { model.project.video }
    var recipe: Recipe { model.history.current }

    init(_ project: Project) {
        _model = StateObject(wrappedValue: EditorModel(project))
    }

    var body: some View {
        VStack(spacing: 10) {
            if !full { header }
            canvas
            HStack {
                Button {
                    full.toggle()
                } label: {
                    Image(
                        systemName: full
                            ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                }.accessibilityLabel("Full screen")
                Spacer()
                Button(model.comparing ? "After" : "Before") {
                    model.comparing.toggle()
                    if video { Task { await model.render() } }
                }.buttonStyle(.bordered)
                Spacer()
                if !full {
                    Button {
                        model.history.undo()
                        model.save()
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .disabled(model.history.past.isEmpty).accessibilityLabel("Undo")
                    Button {
                        model.history.redo()
                        model.save()
                    } label: {
                        Image(systemName: "arrow.uturn.forward")
                    }
                    .disabled(model.history.future.isEmpty).accessibilityLabel("Redo")
                }
            }.padding(.horizontal).frame(minHeight: 44)
            if !full {
                VStack(spacing: 8) {
                    controls
                    Divider()
                    strip {
                        ForEach(Panel.allCases.filter { video ? $0 != .crop : $0 != .video }, id: \.self) { tab in
                            chip(tab.rawValue, panel == tab) {
                                panel = tab
                                tool = tab == .face ? .skin : .brightness
                            }
                        }
                    }
                }.disabled(!model.ready)
            }
        }
        .background(Color("Canvas").ignoresSafeArea())
        .tint(Color.primary)
        .overlay { if let progress = model.progress { progressView(progress) } }
        .interactiveDismissDisabled()
        .task { await model.load() }
        .task(id: recipe) {
            do {
                try await Task.sleep(for: .milliseconds(110))
                await model.render()
            } catch {}
        }
        .onDisappear {
            model.player?.pause()
            model.cancel()
        }
        .sheet(isPresented: $paywall) { Paywall() }
        .sheet(isPresented: $settings) { exportSheet }
        .studioAlert($model.message)
    }

    var header: some View {
        HStack {
            Button {
                if model.save() { dismiss() }
            } label: {
                Image(systemName: "xmark")
            }.accessibilityLabel("Close")
            Spacer()
            Text(verbatim: "LUMÉ").font(.system(.title3, design: .serif)).tracking(4)
            Spacer()
            Button("Export") { settings = true }.disabled(!model.ready)
        }.padding(.horizontal).frame(minHeight: 44)
    }

    @ViewBuilder var canvas: some View {
        ZStack {
            Color.black
            if let player = model.player {
                VideoPlayer(player: player)
            } else if let image = model.comparing ? model.original : model.processed {
                GeometryReader { geo in
                    let size = CGSize(width: image.width, height: image.height)
                    let bounds = AVMakeRect(aspectRatio: size, insideRect: CGRect(origin: .zero, size: geo.size))
                    Image(decorative: image, scale: 1).resizable().scaledToFit()
                        .frame(width: bounds.width, height: bounds.height)
                        .contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local) { position in
                            guard !model.comparing, panel == .light, tool == .spot else { return }
                            model.update { edit in
                                edit.points =
                                    Array(edit.points.suffix(23)) + [
                                        CGPoint(x: position.x / bounds.width, y: position.y / bounds.height)
                                    ]
                                if edit.get(.spot) == 0 { edit.set(.spot, 65) }
                            }
                        }
                        .position(x: bounds.midX, y: bounds.midY)
                }
            } else if model.message == nil {
                ProgressView().tint(.white)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    func strip<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) { content() }.padding(.horizontal)
        }.fixedSize(horizontal: false, vertical: true)
    }

    func chip(_ title: String, _ selected: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(LocalizedStringKey(title)).font(.subheadline.weight(.medium))
                .foregroundStyle(selected ? Color.black : Color.primary)
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(selected ? Color.accentColor : Color.primary.opacity(0.07), in: Capsule())
        }
    }

    func slider(
        _ label: String, value: Double, range: ClosedRange<Double> = 0...100,
        change: @escaping (inout Recipe, Double) -> Void
    ) -> some View {
        HStack {
            Text(LocalizedStringKey(label)).font(.caption)
            Slider(
                value: Binding(
                    get: { value },
                    set: { newValue in
                        if prior == nil { prior = recipe }
                        change(&model.history.current, newValue)
                    }), in: range, step: 1,
                onEditingChanged: { editing in
                    if !editing, let prior {
                        model.history.commit(prior)
                        self.prior = nil
                        model.save()
                    }
                }
            ).tint(.accentColor).accessibilityLabel(Text(LocalizedStringKey(label)))
            Text("\(Int(value))").monospacedDigit().font(.caption)
        }.padding(.horizontal)
    }

    @ViewBuilder var controls: some View {
        switch panel {
        case .face, .light:
            if panel == .face && !video && model.portraits.isEmpty {
                Text("No face detected").padding()
            } else {
                strip {
                    if panel == .face {
                        if !video && model.portraits.count > 1 {
                            ForEach(model.portraits.indices, id: \.self) { index in
                                Button {
                                    if index > 0 && !store.premium { paywall = true } else { face = index }
                                } label: {
                                    Label(String(index + 1), systemImage: face == index ? "person.fill" : "person")
                                }.buttonStyle(.bordered)
                            }
                        }
                        chip("Smart retouch") {
                            guard store.premium else {
                                paywall = true
                                return
                            }
                            model.update { edit in
                                let size =
                                    model.portraits.indices.contains(face) ? model.portraits[face].box.width : 0.35
                                edit.set(.texture, size > 0.4 ? 46 : 32, face: face)
                                edit.set(.tone, 18, face: face)
                                edit.set(.eyes, 23, face: face)
                                edit.set(.circles, 19, face: face)
                            }
                        }
                    } else if !video {
                        chip("Enhance", recipe.enhanced) {
                            if store.premium { model.update { $0.enhanced.toggle() } } else { paywall = true }
                        }
                    }
                    ForEach(
                        Tool.allCases.filter { $0.local == (panel == .face) && (!video || $0 != .spot) },
                        id: \.self
                    ) { item in
                        chip(item.rawValue, tool == item) {
                            if item.premium && !store.premium { paywall = true } else { tool = item }
                        }
                    }
                }
                if tool == .spot { Text("Tap a blemish on the photo").font(.caption) }
                slider(
                    tool.rawValue, value: recipe.get(tool, face: face), range: tool.signed ? -100...100 : 0...100
                ) {
                    $0.set(tool, $1, face: face)
                }
            }
        case .looks: filters
        case .crop:
            strip {
                chip("Rotate") {
                    model.update {
                        $0.turns = ($0.turns + 1) % 4
                        $0.points.removeAll()
                    }
                }
                chip("Flip", recipe.mirror) {
                    model.update {
                        $0.mirror.toggle()
                        $0.points.removeAll()
                    }
                }
                ForEach([0.0, 1.0, 0.8, 9.0 / 16, 16.0 / 9], id: \.self) { ratio in
                    chip(
                        ratio == 0
                            ? "Original" : ratio == 1 ? "1:1" : ratio == 0.8 ? "4:5" : ratio < 1 ? "9:16" : "16:9",
                        recipe.aspect == ratio
                    ) {
                        model.update {
                            $0.aspect = ratio
                            $0.points.removeAll()
                        }
                    }
                }
            }
        case .video: videoControls
        case .profiles: profiles
        }
    }

    var profiles: some View {
        VStack {
            HStack {
                TextField("Profile name", text: $profileName).textFieldStyle(.roundedBorder)
                Button("Save") {
                    guard store.premium else {
                        paywall = true
                        return
                    }
                    library.profiles[profileName] = recipe.style
                    profileName = ""
                }.disabled(profileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }.padding(.horizontal)
            strip {
                ForEach(library.profiles.keys.sorted(), id: \.self) { name in
                    Button(name) {
                        if let value = library.profiles[name], store.premium {
                            model.update { $0.apply(value) }
                        } else {
                            paywall = true
                        }
                    }.buttonStyle(.bordered)
                }
            }
        }
    }
}
