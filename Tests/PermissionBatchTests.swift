// swiftc Sources/ToolHubState.swift Sources/HubLaunchAgent.swift Tests/PermissionBatchTests.swift -o /tmp/test-batch
import Foundation

@main
struct PermissionBatchTests {
    static func main() {
        var empty = PermissionBatch()
        precondition(empty.advance(allowed: false) == nil)
        var batch = PermissionBatch([.swiftmos, .swiftglint, .swiftlogi, .quicksnip, .swiftmos])
        precondition(batch.remaining.count == 4)
        // Wait for a real answer, then request access exactly once.
        precondition(batch.advance(allowed: nil) == nil)
        precondition(batch.advance(allowed: false) == .swiftmos)
        for _ in 0..<20 {
            precondition(batch.advance(allowed: false) == nil)
            precondition(batch.advance(allowed: nil) == nil)
        }
        precondition(batch.current == .swiftmos)
        precondition(batch.advance(allowed: true) == nil)
        precondition(batch.advance(allowed: false) == .swiftglint)
        batch.skip()
        // An app that was approved outside ToolHub must not be prompted again.
        precondition(batch.current == .swiftlogi)
        precondition(batch.advance(allowed: true) == nil)
        precondition(batch.advance(allowed: false) == .quicksnip)
        precondition(batch.advance(allowed: true) == nil)
        precondition(batch.current == nil)
        print("PASS: serial requests, deduplication, delayed status, skip, and external grants")
    }
}
