import SourceKit

/// The interface of a plugin module this Nobuyomi can run: the given ABI, every kind, no imports and no start section.
/// Tests that publish an installed plugin meant to run must pass this (or a real inspected interface), because a
/// plugin without a readable module is refused before it loads.
func makeRunnableBinary(abi: Int = SourceRunner.supportedABIVersions.upperBound) -> PluginBinaryInterface {
    PluginBinaryInterface(abiVersion: abi, imports: [], kinds: MediaKind.allCases)
}
