import CallKit
import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel = CallerViewModel()
    @State private var showingAddSheet = false

    private let goldAccent = Color(red: 0.88, green: 0.75, blue: 0.45)
    private let navyBg = Color(red: 0.05, green: 0.08, blue: 0.16)
    private let cardBg = Color(red: 0.09, green: 0.13, blue: 0.24)

    var body: some View {
        TabView {
            directoryTab
                .tabItem {
                    Label("Directory", systemImage: "person.2.fill")
                }

            LookupView(viewModel: viewModel)
                .tabItem {
                    Label("Lookup", systemImage: "magnifyingglass")
                }
        }
        .tint(goldAccent)
    }

    private var directoryTab: some View {
        NavigationStack {
            ZStack {
                navyBg.ignoresSafeArea()

                List {
                    Section {
                        statusCard
                            .listRowBackground(cardBg)
                    }

                    Section {
                        if viewModel.filteredEntries.isEmpty {
                            ContentUnavailableView(
                                "No Callers Saved",
                                systemImage: "phone.badge.questionmark",
                                description: Text("Tap + to add phone numbers you want identified or blocked.")
                            )
                            .listRowBackground(Color.clear)
                        } else {
                            ForEach(viewModel.filteredEntries) { entry in
                                callerRow(entry)
                                    .listRowBackground(cardBg)
                            }
                            .onDelete(perform: viewModel.delete)
                        }
                    } header: {
                        Text("Caller Directory (\(viewModel.entries.count))")
                            .foregroundStyle(goldAccent)
                    }
                }
                .scrollContentBackground(.hidden)
                .searchable(text: $viewModel.searchText, prompt: "Search name, number, or category")
            }
            .navigationTitle("Osama Alkam ID")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        viewModel.syncWithCallKit()
                    } label: {
                        if viewModel.isSyncing {
                            ProgressView()
                                .tint(goldAccent)
                        } else {
                            Label("Sync", systemImage: "arrow.triangle.2.circlepath")
                                .foregroundStyle(goldAccent)
                        }
                    }
                    .disabled(viewModel.isSyncing)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAddSheet = true
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .foregroundStyle(goldAccent)
                    }
                }
            }
            .sheet(isPresented: $showingAddSheet) {
                AddCallerSheet(viewModel: viewModel, goldAccent: goldAccent)
            }
            .onAppear {
                viewModel.refreshExtensionStatus()
            }
        }
        .tint(goldAccent)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: statusIcon)
                    .foregroundStyle(statusColor)
                    .font(.title3)
                Text(statusTitle)
                    .font(.headline)
                    .foregroundStyle(.white)
                Spacer()
                Button("Refresh") {
                    viewModel.refreshExtensionStatus()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(goldAccent)
            }

            if viewModel.extensionStatus != .enabled {
                Text("Enable in Settings → Phone → Call Blocking & Identification → Osama Alkam ID.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if let message = viewModel.statusMessage {
                Text(message)
                    .font(.caption2)
                    .foregroundStyle(goldAccent)
            }
        }
        .padding(.vertical, 4)
    }

    private func callerRow(_ entry: CallerEntry) -> some View {
        HStack(spacing: 12) {
            Image(systemName: entry.isBlocked ? "hand.raised.fill" : "person.crop.circle.badge.checkmark")
                .font(.title2)
                .foregroundStyle(entry.isBlocked ? .red : goldAccent)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.label)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text(entry.formattedNumber)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                Text(entry.category.rawValue)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(entry.isBlocked ? Color.red.opacity(0.2) : goldAccent.opacity(0.18))
                    .foregroundStyle(entry.isBlocked ? .red : goldAccent)
                    .clipShape(Capsule())

                Button(entry.isBlocked ? "Blocked" : "Allow") {
                    viewModel.toggleBlock(for: entry)
                }
                .font(.caption2)
                .foregroundStyle(entry.isBlocked ? .red : .secondary)
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    private var statusIcon: String {
        switch viewModel.extensionStatus {
        case .enabled: return "checkmark.shield.fill"
        case .disabled: return "exclamationmark.shield.fill"
        default: return "shield.lefthalf.filled"
        }
    }

    private var statusColor: Color {
        switch viewModel.extensionStatus {
        case .enabled: return .green
        case .disabled: return .orange
        default: return goldAccent
        }
    }

    private var statusTitle: String {
        switch viewModel.extensionStatus {
        case .enabled: return "Caller ID Active"
        case .disabled: return "Caller ID Disabled in iOS Settings"
        default: return "Checking CallKit Status..."
        }
    }
}

private struct AddCallerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: CallerViewModel
    let goldAccent: Color

    @State private var phoneNumber = "+962"
    @State private var label = ""
    @State private var category: CallerCategory = .personal
    @State private var isBlocked = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Caller Details") {
                    TextField("International Number (e.g. +962791234567)", text: $phoneNumber)
                        .keyboardType(.phonePad)
                    TextField("Caller Name / Label", text: $label)
                    Picker("Category", selection: $category) {
                        ForEach(CallerCategory.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    Toggle("Block this caller", isOn: $isBlocked)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                            .font(.footnote)
                    }
                }
            }
            .navigationTitle("Add Caller")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let error = viewModel.addEntry(
                            rawPhone: phoneNumber,
                            label: label,
                            category: category,
                            isBlocked: isBlocked
                        ) {
                            errorMessage = error
                        } else {
                            dismiss()
                        }
                    }
                    .foregroundStyle(goldAccent)
                }
            }
        }
    }
}
