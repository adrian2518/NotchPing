// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "NotchPing",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "NotchPing", targets: ["NotchPing"]),
        .executable(name: "notch", targets: ["notch"]),
    ],
    targets: [
        // Pure logic shared by the app and the CLI: payload, rules, dedupe, banner parsing, server security.
        // No AppKit, so it is fully unit-tested.
        .target(name: "NotchPingCore"),
        // The notch app: notification sources (Accessibility, database, local server), model and UI.
        // Development tools (Lab/) are compiled only in debug builds.
        // Localizations live in Resources/Localizable.xcstrings and are compiled into the .app by scripts/bundle.sh.
        .executableTarget(name: "NotchPing", dependencies: ["NotchPingCore"]),
        // CLI: `notch "Title" "Body"`.
        .executableTarget(name: "notch", dependencies: ["NotchPingCore"]),
        .testTarget(name: "NotchPingCoreTests", dependencies: ["NotchPingCore"]),
    ],
    swiftLanguageModes: [.v6]
)
