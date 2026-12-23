// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// swift-tools-version:6.0
// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE.
// SkyGlass.dylib: the Liquid Glass of the menu's buttons, cards and tiles in SwiftUI (built by build/build-skyglass.sh).
import PackageDescription
let package = Package(
    name: "SkyGlass",
    platforms: [.iOS(.v15)],
    products: [.library(name: "SkyGlass", type: .dynamic, targets: ["SkyGlass"])],
    targets: [.target(name: "SkyGlass",
                      swiftSettings: [.swiftLanguageMode(.v5)],
                      linkerSettings: [.unsafeFlags(["-Xlinker", "-install_name", "-Xlinker", "@rpath/SkyGlass.dylib"])])]
)
