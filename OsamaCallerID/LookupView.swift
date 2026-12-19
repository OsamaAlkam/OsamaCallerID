import SwiftUI

struct LookupView: View {
    @ObservedObject var viewModel: CallerViewModel
    @Environment(\.openURL) private var openURL

    @State private var phoneInput = ""
    @State private var result: LookupResult?
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var customNameToSave = ""
    @State private var saveConfirmation: String?
    @State private var showingAPISettings = false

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
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAPISettings = true
                    } label: {
                        Image(systemName: "gearshape.fill")
                            .foregroundStyle(goldAccent)
                    }
                }
            }
            .sheet(isPresented: $showingAPISettings) {
                LookupAPISettingsSheet(goldAccent: goldAccent)
            }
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

            // One-tap Quick Check buttons (WhatsApp & Google)
            HStack(spacing: 10) {
                Button {
                    if let url = URL(string: "https://wa.me/\(item.normalizedNumber)") {
                        openURL(url)
                    }
                } label: {
                    Label("WhatsApp", systemImage: "message.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.green.opacity(0.2))
                        .foregroundStyle(.green)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Button {
                    let query = item.formattedNumber.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                    if let url = URL(string: "https://www.google.com/search?q=\(query)") {
                        openURL(url)
                    }
                } label: {
                    Label("Google Search", systemImage: "globe")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.blue.opacity(0.2))
                        .foregroundStyle(.cyan)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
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

private struct LookupAPISettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let goldAccent: Color

    @State private var config = OnlineLookupConfig.load()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Endpoint URL (use {number})", text: $config.endpointURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("API Key (optional)", text: $config.apiKey)
                    TextField("RapidAPI Host (optional)", text: $config.rapidAPIHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("Online Reverse-Lookup API")
                } footer: {
                    Text("Example RapidAPI URL:\nhttps://truecaller4.p.rapidapi.com/api/v1/getDetails?phone={number}&countryCode=JO")
                }

                if config.isConfigured {
                    Section {
                        Button("Clear API Settings", role: .destructive) {
                            config = OnlineLookupConfig(endpointURL: "", apiKey: "", rapidAPIHost: "")
                            config.save()
                        }
                    }
                }
            }
            .navigationTitle("Lookup API Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        config.save()
                        dismiss()
                    }
                    .foregroundStyle(goldAccent)
                }
            }
        }
    }
}
