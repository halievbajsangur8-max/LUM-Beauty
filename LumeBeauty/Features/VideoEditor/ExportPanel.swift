import LumeCore
import SwiftUI

extension Editor {
    var videoControls: some View {
        ScrollView {
            VStack {
                slider("Start %", value: recipe.start * 100) { $0.start = min($1 / 100, $0.end - 0.01) }
                slider("End %", value: recipe.end * 100) { $0.end = max($1 / 100, $0.start + 0.01) }
                if store.premium {
                    slider("Effect from %", value: recipe.from * 100) { $0.from = min($1 / 100, $0.to - 0.01) }
                    slider("Effect to %", value: recipe.to * 100) { $0.to = max($1 / 100, $0.from + 0.01) }
                }
                chip("Beauty Lock", recipe.lock) {
                    if store.premium { model.update { $0.lock.toggle() } } else { paywall = true }
                }
            }
        }.frame(height: 166)
    }

    var exportSheet: some View {
        NavigationStack {
            Form {
                Picker("Quality", selection: $model.options.edge) {
                    if video {
                        Text(verbatim: "720p").tag(720)
                        Text(verbatim: "1080p · Premium").tag(1080)
                        Text(verbatim: "4K · Premium").tag(2160)
                    } else {
                        Text(verbatim: "JPEG · 2048 px").tag(720)
                        Text("Full size · Premium").tag(2160)
                    }
                }
                if video {
                    Picker("Codec", selection: $model.options.hevc) {
                        Text(verbatim: "H.264").tag(false)
                        Text(verbatim: "HEVC · Premium").tag(true)
                    }
                    Text(verbatim: "\(Int(model.options.mbps)) Mbps")
                    Slider(value: $model.options.mbps, in: 2...60, step: 1)
                    Button("Stories · 720p") { model.options = .init() }
                    Button("Reels · 1080p") { model.options = .init(edge: 1080, hevc: false, mbps: 10) }
                }
                Button("Save to Photos") {
                    settings = false
                    if (model.options.premium || recipe.needsPremium) && !store.premium {
                        Task {
                            try? await Task.sleep(for: .milliseconds(400))
                            paywall = true
                        }
                    } else {
                        model.export()
                    }
                }.buttonStyle(StudioAction())
            }.navigationTitle("Export")
        }.presentationDetents([.medium, .large])
    }

    func progressView(_ value: Double) -> some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea().contentShape(Rectangle()).onTapGesture {}
            VStack {
                if video { ProgressView(value: value) } else { ProgressView() }
                Button("Cancel") { model.cancel() }
            }.padding(26).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24)).padding(40)
        }
    }
}
