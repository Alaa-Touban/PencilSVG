// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "PencilSVG",
    platforms: [.iOS(.v14), .macOS(.v11), .visionOS(.v1)],
    products: [
        .library(name: "PencilSVG", targets: ["PencilSVG"]),
        .executable(name: "pencil2svg", targets: ["pencil2svg"]),
    ],
    targets: [
        .target(name: "PencilSVG"),
        .executableTarget(name: "pencil2svg", dependencies: ["PencilSVG"]),
        .testTarget(name: "PencilSVGTests", dependencies: ["PencilSVG"]),
    ]
)
