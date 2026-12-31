// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "UIFontStudio", platforms: [.macOS("27.0")], products: [
    .library(name: "UIResourceCore", targets: ["UIResourceCore"]),
    .executable(name: "UIFontStudio", targets: ["UIFontStudio"]),
    .executable(name: "uiresource", targets: ["UIResourceCLI"])
], targets: [
    .target(name: "UICompiler", path: "Firmware",
            exclude: ["host_test.c","studio_test.c","page_test.c","integration_example.c","ui_player.c","ui_player.h"],
            sources: ["compiler.c","ui_pack.c","pages.c","link_host.c"], publicHeadersPath:"include"),
    .target(name: "UIResourceCore", dependencies:["UICompiler"], resources:[.copy("RuntimeFiles")]),
    .executableTarget(name: "UIFontStudio", dependencies: ["UIResourceCore"]),
    .executableTarget(name: "UIResourceCLI", dependencies: ["UIResourceCore"]),
    .testTarget(name: "UIResourceCoreTests", dependencies: ["UIResourceCore"])
])
