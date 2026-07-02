// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PlaneAlert",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PlaneAlertCore"),
        .executableTarget(name: "PlaneAlert", dependencies: ["PlaneAlertCore"]),
        .executableTarget(name: "PlaneAlertChecks", dependencies: ["PlaneAlertCore"])
    ]
)
