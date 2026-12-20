// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LumeCore",
    platforms: [.iOS(.v17)],
    products: [.library(name: "LumeCore", targets: ["LumeCore"])],
    targets: [.target(name: "LumeCore")]
)
