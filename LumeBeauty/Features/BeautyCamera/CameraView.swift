import AVFoundation
import LumeCore
import SwiftUI

struct CameraView: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store: Membership
    @State private var camera = Capture()
    @State private var frame: CGImage?
    @State private var video = false
    @State private var torch = false
    @State private var ready = false
    @State private var recording = false
    @State private var busy = false
    @State private var message: String?
    @State private var countdown = 0
    @AppStorage("front") private var front = true
    @AppStorage("grid") private var grid = false
    @AppStorage("delay") private var delay = 0
    @AppStorage("smooth") private var smooth = 28.0
    @AppStorage("cameraLook") private var look = ""
    var onFile: (Incoming, Recipe) -> Void

    var edit: Recipe {
        var recipe = Recipe()
        if store.premium || !Look.all.contains(where: { $0.name == look && $0.premium }) { recipe.look = look }
        if smooth > 0 { recipe.set(.skin, smooth) }
        return recipe
    }

    var body: some View {
        VStack {
            HStack(spacing: 24) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                }.accessibilityLabel("Close")
                Spacer()
                Button {
                    grid.toggle()
                } label: {
                    Image(systemName: "grid")
                }.accessibilityLabel("Grid")
                Button {
                    delay = delay == 0 ? 3 : delay == 3 ? 10 : 0
                } label: {
                    Label("\(delay)", systemImage: "timer")
                }
                if !front && AVCaptureDevice.default(for: .video)?.hasTorch == true {
                    Button {
                        torch.toggle()
                    } label: {
                        Image(systemName: torch ? "bolt.fill" : "bolt.slash")
                    }.accessibilityLabel("Light")
                }
                Button {
                    front.toggle()
                    torch = false
                } label: {
                    Image(systemName: "camera.rotate")
                }.accessibilityLabel("Switch camera")
            }.frame(minHeight: 44).disabled(busy || recording)
            ZStack {
                if let frame {
                    Image(decorative: frame, scale: 1).resizable().scaledToFit()
                        .overlay {
                            if grid {
                                Canvas { context, size in
                                    var path = Path()
                                    for n in [CGFloat(1) / 3, CGFloat(2) / 3] {
                                        path.move(to: .init(x: n * size.width, y: 0))
                                        path.addLine(to: .init(x: n * size.width, y: size.height))
                                        path.move(to: .init(x: 0, y: n * size.height))
                                        path.addLine(to: .init(x: size.width, y: n * size.height))
                                    }
                                    context.stroke(path, with: .color(.white.opacity(0.6)), lineWidth: 1)
                                }
                            }
                        }
                }
                if countdown > 0 { Text("\(countdown)").font(.largeTitle.bold()) }
            }.frame(maxHeight: .infinity)
            Group {
                HStack {
                    Text("Skin")
                    Slider(value: $smooth, in: 0...100)
                }
                HStack {
                    Picker("Filters", selection: $look) {
                        Text("Original").tag("")
                        ForEach(Look.all.filter { !$0.premium || store.premium }) { item in
                            Text(verbatim: item.name).tag(item.name)
                        }
                    }
                    Picker("Mode", selection: $video) {
                        Text("Photo").tag(false)
                        Text("Video").tag(true)
                    }.pickerStyle(.segmented)
                }
            }.disabled(recording || busy)
            Button {
                if recording {
                    busy = true
                    camera.snap()
                    return
                }
                busy = true
                Task {
                    for i in (0..<delay).reversed() {
                        countdown = i + 1
                        try? await Task.sleep(for: .seconds(1))
                    }
                    countdown = 0
                    recording = video
                    busy = !video
                    camera.snap()
                }
            } label: {
                Circle().fill(video ? Color.red : Color.white).frame(
                    width: recording ? 36 : 58, height: recording ? 36 : 58
                )
                .frame(width: 72, height: 72).overlay(Circle().stroke(.white, lineWidth: 2))
            }.disabled(!ready || busy).accessibilityLabel(recording ? "Stop" : "Capture")
        }
        .padding().background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark)
        .onChange(of: edit, initial: true) { _, value in camera.set(value) }
        .onAppear {
            camera.preview = { image in DispatchQueue.main.async { frame = image } }
            camera.completion = { result in
                DispatchQueue.main.async {
                    busy = false
                    recording = false
                    switch result {
                    case .success(let file):
                        onFile(file, edit)
                        dismiss()
                    case .failure(let error): message = error.localizedDescription
                    }
                }
            }
        }
        .task(id: [front, torch, video]) {
            ready = false
            do {
                try await camera.configure(front: front, torch: torch, sound: video)
                if !Task.isCancelled { ready = true }
            } catch { message = error.localizedDescription }
        }
        .onDisappear { camera.stop() }.studioAlert($message)
    }
}
