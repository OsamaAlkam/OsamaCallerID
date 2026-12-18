import CallKit
import Foundation
import SwiftUI

@MainActor
final class CallerViewModel: ObservableObject {
    @Published var entries: [CallerEntry] = []
    @Published var searchText: String = ""
    @Published var extensionStatus: CXCallDirectoryManager.EnabledStatus = .unknown
    @Published var statusMessage: String?
    @Published var isSyncing: Bool = false

    private let store = CallerStore()

    init() {
        load()
        refreshExtensionStatus()
    }

    var filteredEntries: [CallerEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return entries }
        return entries.filter { entry in
            entry.label.localizedCaseInsensitiveContains(query)
                || entry.formattedNumber.contains(query)
                || entry.category.rawValue.localizedCaseInsensitiveContains(query)
        }
    }

    func load() {
        entries = store.loadEntries()
    }

    func addEntry(rawPhone: String, label: String, category: CallerCategory, isBlocked: Bool) -> String? {
        guard let normalized = CallerStore.normalizePhoneNumber(rawPhone) else {
            return "Enter a valid international number (e.g. +962791234567)."
        }
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedLabel.isEmpty else {
            return "Please enter a caller name or label."
        }

        let newEntry = CallerEntry(
            phoneNumber: normalized,
            label: trimmedLabel,
            category: category,
            isBlocked: isBlocked
        )
        entries.removeAll { $0.phoneNumber == normalized }
        entries.append(newEntry)
        entries.sort { $0.phoneNumber < $1.phoneNumber }
        persistAndSync()
        return nil
    }

    func toggleBlock(for entry: CallerEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[index].isBlocked.toggle()
        persistAndSync()
    }

    func delete(at offsets: IndexSet) {
        let itemsToDelete = offsets.map { filteredEntries[$0].id }
        entries.removeAll { itemsToDelete.contains($0.id) }
        persistAndSync()
    }

    func refreshExtensionStatus() {
        CXCallDirectoryManager.sharedInstance.getEnabledStatusForExtension(
            withIdentifier: CallerStore.extensionBundleID
        ) { [weak self] status, error in
            Task { @MainActor in
                guard let self else { return }
                self.extensionStatus = status
                if let error {
                    self.statusMessage = error.localizedDescription
                }
            }
        }
    }

    func syncWithCallKit() {
        isSyncing = true
        statusMessage = nil
        CXCallDirectoryManager.sharedInstance.reloadExtension(
            withIdentifier: CallerStore.extensionBundleID
        ) { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                self.isSyncing = false
                if let error {
                    self.statusMessage = "Sync failed: \(error.localizedDescription)"
                } else {
                    self.statusMessage = "Synced \(self.entries.count) caller(s) to iOS."
                }
                self.refreshExtensionStatus()
            }
        }
    }

    private func persistAndSync() {
        store.saveEntries(entries)
        syncWithCallKit()
    }
}
