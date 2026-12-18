import CallKit
import Foundation

final class CallDirectoryHandler: CXCallDirectoryProvider {

    override func beginRequest(with context: CXCallDirectoryExtensionContext) {
        context.delegate = self

        let store = CallerStore()
        let entries = store.loadEntries().sorted { $0.phoneNumber < $1.phoneNumber }

        if context.isIncremental {
            context.removeAllBlockingEntries()
            context.removeAllIdentificationEntries()
        }

        addBlockingPhoneNumbers(from: entries, to: context)
        addIdentificationPhoneNumbers(from: entries, to: context)

        context.completeRequest()
    }

    private func addBlockingPhoneNumbers(
        from entries: [CallerEntry],
        to context: CXCallDirectoryExtensionContext
    ) {
        for entry in entries where entry.isBlocked {
            context.addBlockingEntry(withNextSequentialPhoneNumber: entry.phoneNumber)
        }
    }

    private func addIdentificationPhoneNumbers(
        from entries: [CallerEntry],
        to context: CXCallDirectoryExtensionContext
    ) {
        for entry in entries {
            context.addIdentificationEntry(
                withNextSequentialPhoneNumber: entry.phoneNumber,
                label: entry.callKitLabel
            )
        }
    }
}

extension CallDirectoryHandler: CXCallDirectoryExtensionContextDelegate {
    func requestFailed(for extensionContext: CXCallDirectoryExtensionContext, withError error: Error) {
        NSLog("OsamaCallerID CallDirectoryHandler failed: \(error.localizedDescription)")
    }
}
