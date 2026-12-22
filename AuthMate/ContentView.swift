import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: AccountStore
    @State private var showingAddAccount = false
    @State private var searchText = ""
    @State private var isPopoverVisible = true
    @FocusState private var searchFocused: Bool

    private var filteredAccounts: [OTPAccount] {
        guard !searchText.isEmpty else { return store.accounts }
        let query = searchText.lowercased()
        return store.accounts.filter {
            $0.issuer?.lowercased().contains(query) == true || $0.name.lowercased().contains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Floating transparent header
            HStack(alignment: .center) {
                Text("AuthMate")
                    .font(.title3)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)

                Spacer(minLength: 12)

                if !store.accounts.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)
                        TextField("Search", text: $searchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .frame(maxWidth: .infinity)
                            .focused($searchFocused)
                            .onKeyPress(.escape) {
                                searchText = ""
                                searchFocused = false
                                return .handled
                            }
                        if !searchText.isEmpty {
                            Button(action: {
                                searchText = ""
                                searchFocused = false
                            }) {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(maxWidth: 140, minHeight: 28)
                    .glassEffect(.regular, in: .capsule)
                }

                // One container so the glass shapes blend like system controls
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        Button(action: {
                            showingAddAccount = true
                        }) {
                            Image(systemName: "plus")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.primary)
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .help("Add account")

                        Button(action: {
                            confirmQuit()
                        }) {
                            Image(systemName: "power")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(.secondary)
                                .frame(width: 28, height: 28)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .help("Quit")
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)

            // Account list
            if store.accounts.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "lock.shield")
                        .font(.system(size: 44))
                        .foregroundColor(.secondary)
                    Text("No Accounts")
                        .font(.headline)
                    Text("Press + to add an account\nor paste an otpauth:// URI")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxHeight: .infinity)
            } else if filteredAccounts.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 44))
                        .foregroundColor(.secondary)
                    Text("No Results")
                        .font(.headline)
                    Text("No accounts match \"\(searchText)\"")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredAccounts) { account in
                            AccountRowView(account: account)
                                .contextMenu {
                                    Button(role: .destructive) {
                                        confirmDelete(account)
                                    } label: {
                                        Label("Delete…", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(width: 340, height: 500)
        .background {
            WindowConfigurator(isVisible: $isPopoverVisible)
        }
        .environment(\.isPopoverVisible, isPopoverVisible)
        .onChange(of: isPopoverVisible) { _, visible in
            if visible { KeychainManager.retryAfterDenial() }
        }
        .popover(isPresented: $showingAddAccount) {
            AddAccountView()
        }
    }

    /// Deleting also removes the secret from the Keychain, so it can't be undone.
    private func confirmDelete(_ account: OTPAccount) {
        var label = account.name
        if let issuer = account.issuer, !issuer.isEmpty { label = "\(issuer) (\(account.name))" }

        let alert = NSAlert()
        alert.messageText = String(localized: "Delete \(label)?")
        alert.informativeText = String(localized: "The secret will be permanently removed and AuthMate will no longer generate codes for this account. Make sure you have another way to sign in.")
        alert.alertStyle = .warning
        let deleteButton = alert.addButton(withTitle: String(localized: "Delete"))
        deleteButton.hasDestructiveAction = true
        deleteButton.keyEquivalent = ""  // Return must not delete by accident
        let cancelButton = alert.addButton(withTitle: String(localized: "Cancel"))
        cancelButton.keyEquivalent = "\u{1b}"

        guard alert.runModal() == .alertFirstButtonReturn,
              let index = store.accounts.firstIndex(where: { $0.id == account.id }) else { return }
        withAnimation {
            store.delete(at: IndexSet(integer: index))
        }
    }

    private func confirmQuit() {
        let alert = NSAlert()
        alert.messageText = String(localized: "Do you want to quit AuthMate?")
        alert.informativeText = String(localized: "The app will close and will no longer be available in the menu bar.")
        alert.alertStyle = .warning
        alert.addButton(withTitle: String(localized: "Quit"))
        alert.addButton(withTitle: String(localized: "Cancel"))

        if alert.runModal() == .alertFirstButtonReturn {
            NSApplication.shared.terminate(nil)
        }
    }
}
