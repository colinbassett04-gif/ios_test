import SwiftUI
import WebKit

struct SetupView: View {
    let canCancel: Bool
    let onOpen: (URL, Bool) -> Void
    let onCancel: () -> Void
    let onCleared: () -> Void

    @State var address: String
    @State var blockOutside: Bool
    @State private var badAddress = false
    @State private var confirmClear = false
    @State private var cleared = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("example.com", text: $address)
                        .keyboardType(.URL)
                        .textContentType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($typing)
                        .onSubmit(open)
                        .onChange(of: address) { _ in badAddress = false }
                        .accessibilityIdentifier("address")
                } header: {
                    Text("Website")
                } footer: {
                    if badAddress {
                        Text("That isn't a web address. Try something like example.com.")
                            .foregroundColor(.red)
                    }
                }

                Section("Links to other sites") {
                    Picker("Links to other sites", selection: $blockOutside) {
                        Text("Open in Safari").tag(false)
                        Text("Block").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section("Gestures") {
                    gesture("chevron.backward", "Swipe from the left edge to go back")
                    gesture("arrow.clockwise", "Pull down to refresh")
                    gesture("hand.tap", "Tap the top-left corner 3 times to come back here")
                }

                Section {
                    Button(cleared ? "Logins and data cleared" : "Clear logins and data", role: .destructive) {
                        confirmClear = true
                    }
                    .disabled(cleared)
                    .confirmationDialog("This signs you out of every site used in this app.",
                                        isPresented: $confirmClear, titleVisibility: .visible) {
                        Button("Clear logins and data", role: .destructive, action: clear)
                    }
                }
            }
            .navigationTitle("Porthole")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if canCancel { Button("Cancel", action: onCancel) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Open", action: open).disabled(address.isEmpty)
                }
            }
        }
        .onAppear { if address.isEmpty { typing = true } }
        .interactiveDismissDisabled(!canCancel)
    }

    private func gesture(_ icon: String, _ text: String) -> some View {
        Label { Text(text) } icon: { Image(systemName: icon) }
    }

    private func open() {
        guard let url = SiteRules.normalize(address) else {
            badAddress = true
            DispatchQueue.main.async { typing = true }
            return
        }
        onOpen(url, blockOutside)
    }

    private func clear() {
        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
                                                modifiedSince: .distantPast) {
            cleared = true
            onCleared()
        }
    }
}
