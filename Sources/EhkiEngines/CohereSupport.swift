public enum CohereSupport {
    public static let leastMemory: UInt64 = 7_000_000_000

    public static func canRun(isPad: Bool, hasTestedGraphics: Bool, memory: UInt64) -> Bool {
        isPad && hasTestedGraphics && memory >= leastMemory
    }
}
