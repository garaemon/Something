// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "CoverageReport",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "coverage-report", targets: ["coverage-report"])
    ],
    targets: [
        .target(name: "CoverageReportCore"),
        .executableTarget(
            name: "coverage-report",
            dependencies: ["CoverageReportCore"]
        ),
        .testTarget(
            name: "CoverageReportCoreTests",
            dependencies: ["CoverageReportCore"]
        ),
    ]
)
