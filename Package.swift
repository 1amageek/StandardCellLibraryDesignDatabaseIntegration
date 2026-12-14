// swift-tools-version: 6.4
import PackageDescription

func releasedDependency(named name: String, exactVersion: Version) -> Package.Dependency {
    .package(
        url: "https://github.com/1amageek/\(name).git",
        exact: exactVersion
    )
}

let package = Package(
    name: "StandardCellLibraryDesignDatabaseIntegration",
    platforms: [.macOS("27.0")],
    products: [
        .library(
            name: "StandardCellLibraryDesignDatabaseSchema",
            targets: ["StandardCellLibraryDesignDatabaseSchema"]
        ),
        .library(
            name: "StandardCellLibraryDesignDatabaseRuntimeAdapter",
            targets: ["StandardCellLibraryDesignDatabaseRuntimeAdapter"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/1amageek/CircuiteFoundation.git", exact: "26.1021.1"),
        .package(url: "https://github.com/1amageek/DesignDatabase.git", revision: "de202c729d1a1eb2d3aa6a3e2bbe1a12913eb058"),
        .package(url: "https://github.com/1amageek/PDKKit.git", revision: "d5f5200ae49731889072f3a71f4eee4d81ea0f3f"),
        .package(url: "https://github.com/1amageek/PDKDesignDatabaseIntegration.git", revision: "502b874bc4c63c90086199d8c8aa7b56edb42618"),
        .package(
            url: "https://github.com/1amageek/database-kit.git",
            exact: "26.0809.4"
        ),
        .package(
            url: "https://github.com/1amageek/database-types.git",
            exact: "26.0730.0"
        ),
        // Resolve the framework namespace API without importing StorageKit.
        .package(url: "https://github.com/1amageek/storage-kit.git", exact: "26.0807.0"),
        .package(
            url: "https://github.com/1amageek/database-framework.git",
            exact: "26.0809.1",
            traits: ["SQLite"]
        ),
    ],
    targets: [
        .target(
            name: "StandardCellLibraryDesignDatabaseSchema",
            dependencies: [
                .product(name: "CircuiteFoundation", package: "CircuiteFoundation"),
                .product(name: "CircuiteFoundationCrypto", package: "CircuiteFoundation"),
                .product(name: "DesignDatabaseCore", package: "DesignDatabase"),
                .product(name: "PDKCore", package: "PDKKit"),
                .product(name: "PDKStandardViews", package: "PDKKit"),
                .product(name: "PDKDesignDatabaseSchema", package: "PDKDesignDatabaseIntegration"),
                .product(name: "DatabaseKit", package: "database-kit"),
                .product(name: "DatabaseTypes", package: "database-types"),
                .product(name: "DatabaseTypesFoundation", package: "database-types"),
            ],
            exclude: ["DESIGN.md"]
        ),
        .target(
            name: "StandardCellLibraryDesignDatabaseRuntimeAdapter",
            dependencies: [
                "StandardCellLibraryDesignDatabaseSchema",
                .product(name: "CircuiteFoundation", package: "CircuiteFoundation"),
                .product(name: "CircuiteFoundationFoundation", package: "CircuiteFoundation"),
                .product(name: "CircuiteFoundationCrypto", package: "CircuiteFoundation"),
                .product(name: "DesignDatabaseCore", package: "DesignDatabase"),
                .product(name: "DesignDatabaseRuntime", package: "DesignDatabase"),
                .product(name: "PDKCore", package: "PDKKit"),
                .product(name: "PDKStandardViews", package: "PDKKit"),
                .product(name: "PDKDesignDatabaseSchema", package: "PDKDesignDatabaseIntegration"),
                .product(name: "PDKDesignDatabaseRuntimeAdapter", package: "PDKDesignDatabaseIntegration"),
                .product(name: "Database", package: "database-framework"),
            ],
            exclude: ["DESIGN.md"]
        ),
        .testTarget(
            name: "StandardCellLibraryDesignDatabaseIntegrationTests",
            dependencies: [
                "StandardCellLibraryDesignDatabaseSchema",
                "StandardCellLibraryDesignDatabaseRuntimeAdapter",
                .product(name: "CircuiteFoundation", package: "CircuiteFoundation"),
                .product(name: "CircuiteFoundationFoundation", package: "CircuiteFoundation"),
                .product(name: "DesignDatabaseCore", package: "DesignDatabase"),
                .product(name: "DesignDatabaseRuntime", package: "DesignDatabase"),
                .product(name: "PDKCore", package: "PDKKit"),
                .product(name: "PDKStandardViews", package: "PDKKit"),
                .product(name: "PDKDesignDatabaseSchema", package: "PDKDesignDatabaseIntegration"),
                .product(name: "PDKDesignDatabaseRuntimeAdapter", package: "PDKDesignDatabaseIntegration"),
                .product(name: "Database", package: "database-framework"),
            ]
        ),
    ]
)
