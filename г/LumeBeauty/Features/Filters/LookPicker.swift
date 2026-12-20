import LumeCore
import SwiftUI

extension Editor {
    var filters: some View {
        VStack(spacing: 4) {
            strip {
                ForEach(
                    ["", "Favorites"]
                        + Look.all.map(\.group).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } },
                    id: \.self
                ) { group in
                    chip(group.isEmpty ? "All" : group, selectedGroup == group) { selectedGroup = group }
                }
            }
            strip {
                chip("Original", recipe.look.isEmpty) { model.update { $0.look = "" } }
                ForEach(
                    Look.all.filter {
                        selectedGroup.isEmpty || $0.group == selectedGroup
                            || (selectedGroup == "Favorites" && library.favorites.contains($0.name))
                    }
                ) { look in
                    VStack(spacing: 3) {
                        Button {
                            if look.premium && !store.premium {
                                paywall = true
                            } else {
                                model.update { $0.look = look.name }
                            }
                        } label: {
                            VStack {
                                if let thumb = model.thumbnails[look.name] {
                                    Image(decorative: thumb, scale: 1).resizable().scaledToFill()
                                        .frame(width: 64, height: 66).clipped().clipShape(
                                            RoundedRectangle(cornerRadius: 12))
                                }
                                Text(verbatim: look.name).font(.caption).bold(recipe.look == look.name)
                            }
                        }
                        Button {
                            library.star(look.name)
                        } label: {
                            Image(systemName: library.favorites.contains(look.name) ? "heart.fill" : "heart")
                                .frame(width: 44, height: 30)
                        }.accessibilityLabel("Favorites")
                    }
                }
            }
            slider("Intensity", value: recipe.strength) { $0.strength = $1 }
        }
    }
}
