import CoreImage
import LumeCore
import StoreKit
import SwiftUI

struct Paywall: View {
    @EnvironmentObject var store: Membership
    @EnvironmentObject var library: Library
    @Environment(\.dismiss) var dismiss
    @State var compare = false
    @State var source: CGImage?
    @State var output: CGImage?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let image = compare ? source : output {
                        Image(decorative: image, scale: 1).resizable().scaledToFit().frame(maxHeight: 210)
                        Button(compare ? "After" : "Before") { compare.toggle() }
                    } else {
                        Image("Emblem").resizable().scaledToFit().frame(height: 145)
                    }
                    Text(verbatim: "LUMÉ Premium").font(.system(.largeTitle, design: .serif))
                    Label("32 looks and portrait tools", systemImage: "sparkles")
                    Label("Profiles and batch export", systemImage: "square.stack")
                    Label("Full-size photos and HD video", systemImage: "film")
                    if store.premium {
                        Text("Premium active").bold()
                    } else {
                        ForEach(store.products, id: \.id) { product in
                            Plan(product: product)
                        }
                        if store.busy {
                            ProgressView()
                        } else if store.products.isEmpty {
                            Button("Reload plans") { Task { await store.load() } }
                        }
                        Text(
                            "Renews automatically unless canceled at least 24 hours before the end of the period. Manage in Apple account settings."
                        )
                        .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button("Restore purchases") { Task { await store.purchase(nil) } }.disabled(store.busy)
                    LegalLinks()
                }.padding().multilineTextAlignment(.center)
            }
            .background(Color("Canvas").ignoresSafeArea())
            .toolbar { Button("Close") { dismiss() } }
            .task { if !store.premium { await store.load() } }
            .task {
                if let project = library.projects.first(where: { !$0.video }),
                    let original = try? await ProjectThumbnail.makeLarge(project)
                {
                    source = original
                    output = try? await Self.demo(original)
                }
            }
            .studioAlert($store.message)
        }.tint(Color.primary)
    }

    nonisolated static func demo(_ input: CGImage) async throws -> CGImage {
        var recipe = Recipe()
        recipe.look = "Silk"
        recipe.enhanced = true
        return try StudioEngine.frame(StudioEngine.render(CIImage(cgImage: input), recipe, faces: []))
    }
}

extension ProjectThumbnail {
    nonisolated static func makeLarge(_ project: Project) async throws -> CGImage {
        try LumeCore.Preview.decode(Data(contentsOf: project.source, options: .mappedIfSafe), limit: 640)
    }
}

struct Plan: View {
    @EnvironmentObject var store: Membership
    let product: Product
    @State var trial: String?
    var body: some View {
        Button {
            Task { await store.purchase(product) }
        } label: {
            VStack {
                HStack {
                    Text(product.id == Membership.ids[0] ? "Monthly" : "Yearly")
                    Spacer()
                    Text(verbatim: product.displayPrice)
                }
                if let trial { Text(verbatim: trial).font(.footnote) }
            }
        }
        .buttonStyle(StudioAction()).disabled(store.busy)
        .task {
            guard let subscription = product.subscription, let offer = subscription.introductoryOffer,
                offer.paymentMode == .freeTrial, await subscription.isEligibleForIntroOffer
            else { return }
            let formatter = DateComponentsFormatter()
            formatter.unitsStyle = .full
            let count = offer.period.value * offer.periodCount
            let components: DateComponents
            switch offer.period.unit {
            case .day: components = DateComponents(day: count)
            case .week: components = DateComponents(day: count * 7)
            case .month: components = DateComponents(month: count)
            case .year: components = DateComponents(year: count)
            @unknown default: return
            }
            if let value = formatter.string(from: components) {
                trial = String(localized: "Free trial") + " · " + value
            }
        }
    }
}
