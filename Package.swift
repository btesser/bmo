// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BMOFace",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "BMOFace", targets: ["BMOFace"]),
        .executable(name: "FaceApp", targets: ["FaceApp"]),
        .executable(name: "RenderDemo", targets: ["RenderDemo"])
    ],
    targets: [
        .target(name: "BMOFace"),
        .executableTarget(name: "FaceApp", dependencies: ["BMOFace"]),
        .executableTarget(name: "RenderDemo", dependencies: ["BMOFace"]),
        .testTarget(name: "FaceAppTests", dependencies: ["FaceApp", "BMOFace"]),
        .testTarget(name: "BMOFaceTests", dependencies: ["BMOFace"])
    ]
)
