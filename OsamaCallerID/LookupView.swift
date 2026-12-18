import SwiftUI

struct LookupView: View {
    @ObservedObject var viewModel: CallerViewModel

    @State private var phoneInput = ""
    @State private var result: LookupResult?
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var customNameToSave = ""
    @State private var saveConfirmation: String?

    private let lookupService = NumberLookupService()
    private let goldAccent = Color(red: 0.88, green: 0.75, blue: 0.45)
    private let navyBg = Color(red: 0.05, green: 0.08, blue: 0.16)
    private let cardBg = Color(red: 0.09, green: 0.13, blue: 0.24)

    var body: some View {
        NavigationStack {
            ZStack {
                navyBg.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {
                        searchCard

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 4)
                        }

                        if let result {
                            resultCard(result)
                        }

                        if let saveConfirmation {
                            Label(saveConfirmation, systemImage: "checkmark.circle.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.green)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Number Lookup")
        }
        .tint(goldAccent)
    }

    private var searchCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Enter a phone number")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(goldAccent)

            HStack(spacing: 10) {
                TextField("e.g. 0791234567 or +96279...", text: $phoneInput)
                    .keyboardType(.phonePad)
                    .textFieldStyle(.plain)
                    .padding(12)
                    .background(navyBg)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(.white)

                if !phoneInput.isEmpty {
                    Button {
                        phoneInput = ""
                        result = nil
                        errorMessage = nil
                        saveConfirmation = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Button {
                performLookup()
            } label: {
                HStack {
                    if isSearching {
                        ProgressView()
                            .tint(.black)
                    } else {
                        Image(systemName: "magnifyingglass")
                    }
                    Text(isSearching ? "Searching..." : "Find Caller Name")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(goldAccent)
                .foregroundStyle(.black)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .disabled(isSearching || phoneInput.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding()
        .background(cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func resultCard(_ item: LookupResult) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: item.name != nil ? "person.crop.circle.badge.checkmark" : "questionmark.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(item.isBlocked ? .red : goldAccent)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name ?? "Unknown Caller")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text(item.formattedNumber)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider().overlay(Color.white.opacity(0.1))

            HStack {
                Label(item.source, systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(goldAccent)
                Spacer()
                if let region = item.carrierOrRegion {
                    Text(region)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            if item.source != "Caller ID Directory" {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Enter name to save to Caller ID", text: $customNameToSave)
                        .textFieldStyle(.plain)
                        .padding(10)
                        .background(navyBg)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .foregroundStyle(.white)

                    Button {
                        let nameToSave = customNameToSave.trimmingCharacters(in: .whitespacesAndNewlines)
                        let finalName = nameToSave.isEmpty ? (item.name ?? "") : nameToSave
                        if let err = viewModel.addEntry(
                            rawPhone: item.formattedNumber,
                            label: finalName,
                            category: item.category ?? .personal,
                            isBlocked: false
                        ) {
                            errorMessage = err
                        } else {
                            saveConfirmation = "Saved \"\(finalName)\" to Caller ID!"
                            errorMessage = nil
                        }
                    } label: {
                        Label("Save to Caller ID", systemImage: "plus.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(goldAccent.opacity(0.2))
                            .foregroundStyle(goldAccent)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .disabled(customNameToSave.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && item.name == nil)
                }
            }
        }
        .padding()
        .background(cardBg)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func performLookup() {
        errorMessage = nil
        saveConfirmation = nil
        isSearching = true

        Task {
            let found = await lookupService.lookup(rawInput: phoneInput, directoryEntries: viewModel.entries)
            isSearching = false
            if let found {
                result = found
                customNameToSave = found.name ?? ""
            } else {
                result = nil
                errorMessage = "Enter a valid phone number (e.g. 0791234567 or +962791234567)."
            }
        }
    }
}
