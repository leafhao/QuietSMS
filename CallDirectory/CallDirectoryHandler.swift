import CallKit
import Foundation

final class CallDirectoryHandler: CXCallDirectoryProvider {
    override func beginRequest(with context: CXCallDirectoryExtensionContext) {
        do {
            let directory = try CallVault.load()
            if context.isIncremental {
                context.removeAllBlockingEntries()
                context.removeAllIdentificationEntries()
            }
            for n in directory.blocks {
                context.addBlockingEntry(withNextSequentialPhoneNumber: n)
            }
            for mark in directory.marks {
                context.addIdentificationEntry(withNextSequentialPhoneNumber: mark.key, label: mark.label)
            }
            context.completeRequest()
        } catch {
            context.cancelRequest(withError: error)
        }
    }
}
