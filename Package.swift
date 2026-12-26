// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PhononMac",
    platforms: [.macOS(.v15)],
    products: [.library(name: "SpeechCore", targets: ["SpeechCore"]),
               .library(name: "UpdateCore", targets: ["UpdateCore"])],
    dependencies: [.package(path: "Vendor/PhononTTS"),
                   .package(url: "https://github.com/weichsel/ZIPFoundation.git", revision: "22787ffb59de99e5dc1fbfe80b19c97a904ad48d")],
    targets: [
        .target(name: "SonicDSP", path: "Vendor/Sonic", publicHeadersPath: "include"),
        .target(name: "SpeechCore", dependencies: ["SonicDSP", .product(name: "ptts", package: "PhononTTS"),
                                                    .product(name: "ZIPFoundation", package: "ZIPFoundation")],
                resources: [.process("Resources")]),
        .target(name: "UpdateCore"),
        .target(name: "VoiceCatalog", dependencies: ["SpeechCore"], path: "Shared"),
        .testTarget(name: "SpeechCoreTests", dependencies: ["SpeechCore", .product(name: "ptts", package: "PhononTTS")]),
        .testTarget(name: "UpdateCoreTests", dependencies: ["UpdateCore"]),
        .testTarget(name: "VoiceCatalogTests", dependencies: ["VoiceCatalog"]),
    ],
    swiftLanguageModes: [.v5]
)
