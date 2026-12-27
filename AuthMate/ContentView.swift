import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: AccountStore
    @State private var showingAddAccount = false
    @State private var searchText = ""
    @State private var isPopoverVisible = true
    /// Account copied with Return; the counter makes repeated copies of the same one register
    @State private var returnCopy: (id: UUID, count: Int)?
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @FocusState private var searchFocused: Bool
    @Environment(\.colorScheme) private var colorScheme

    private var filteredAccounts: [OTPAccount] {
        guard !searchText.isEmpty else { return store.accounts }
        let query = searchText.lowercased()
        return store.accounts.filter {
            $0.issuer?.lowercased().contains(query) == true || $0.name.lowercased().contains(query)
        }
    }

    /// The account Return copies: the first match, only while searching
    private var returnTarget: OTPAccount? {
        searchText.isEmpty ? nil : filteredAccounts.first
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            // Account list
            if store.accounts.isEmpty {
                emptyState
            } else if filteredAccounts.isEmpty {
                noResults
            } else {
                ScrollView {
                    // Not lazy: rebuilding cards as they scrolled in was what made scrolling stutter
                    TileGrid(spacing: 10) {
                        ForEach(filteredAccounts) { account in
                            AccountTileView(
                                account: account,
                                isReturnTarget: account.id == returnTarget?.id,
                                copyTrigger: returnCopy?.id == account.id ? returnCopy?.count ?? 0 : 0
                            )
                                .contextMenu {
                                    Button(role: .destructive) {
                                        confirmDelete(account)
                                    } label: {
                                        Label("Delete…", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 6)
                    .padding(.bottom, 10)
                }
                .scrollPosition($scrollPosition)
                .modifier(EdgeFade())
                .onScrollPhaseChange { _, phase in AccountTileView.isScrolling = phase.isScrolling }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(width: 340, height: 500)
        .background {
            WindowConfigurator(isVisible: $isPopoverVisible)
        }
        .environment(\.isPopoverVisible, isPopoverVisible)
        .onChange(of: isPopoverVisible) { _, visible in
            if visible {
                KeychainManager.retryAfterDenial()
                // Ready to type: open, "git", Return
                DispatchQueue.main.async { searchFocused = true }
            } else {
                searchText = ""
                AccountTileView.isScrolling = false  // closed mid-scroll: the end may never arrive
            }
        }
        // The first match must be on screen: it's the one Return copies
        .onChange(of: searchText) { scrollPosition.scrollTo(edge: .top) }
        .popover(isPresented: $showingAddAccount) {
            AddAccountView()
        }
    }

    /// Periwinkle, the app's own accent
    private var focusTint: Color {
        colorScheme == .dark ? CardColorModel.accentHighlight(for: 7) : CardColorModel.accent(for: 7)
    }

    private static let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    // One glass container so the shapes blend like system controls
    private var header: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                if store.accounts.isEmpty {
                    Text("AuthMate").font(.title3.weight(.semibold)).padding(.leading, 4)
                    Spacer()
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 12, weight: searchFocused ? .bold : .medium))
                            .foregroundColor(searchFocused ? focusTint : .secondary)
                        TextField("Search", text: $searchText)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .focused($searchFocused)
                            .onSubmit {
                                guard let target = returnTarget else { return }
                                returnCopy = (target.id, (returnCopy?.count ?? 0) + 1)
                            }
                            .onKeyPress(.escape) {
                                searchText = ""
                                searchFocused = false
                                return .handled
                            }
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                                searchFocused = false
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 11)
                    .frame(maxWidth: .infinity, minHeight: 30)
                    // The whole capsule focuses the field, not just the text
                    .contentShape(Capsule())
                    .onTapGesture { searchFocused = true }
                    // Before the glass: added after it, the border ends up behind and gets blurred
                    .overlay {
                        Capsule()
                            .strokeBorder(focusTint, lineWidth: 2)
                            .opacity(searchFocused ? 1 : 0)
                            .allowsHitTesting(false)
                    }
                    .glassEffect(.regular, in: .capsule)
                    .animation(.easeOut(duration: 0.15), value: searchFocused)
                }

                Button { showingAddAccount = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.primary)
                        .frame(width: 30, height: 30)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .help("Add account")

                Menu {
                    Section {
                        Button("Quit") { confirmQuit() }
                    } header: {
                        Text(verbatim: "AuthMate \(Self.version)")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.secondary)
                        .frame(width: 30, height: 30)
                        .contentShape(Circle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .glassEffect(.regular.interactive(), in: .circle)
                .help("More")
            }
        }
        .padding(.horizontal, 13)
        .padding(.top, 13)
        .padding(.bottom, 6)
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            ZStack {
                PastelOrb(colorIndex: 0, size: 58, progress: 0.45).offset(x: -84, y: 14)
                PastelOrb(colorIndex: 4, size: 58, progress: 0.9).offset(x: 84, y: 14)
                PastelOrb(colorIndex: 7, size: 92, progress: 0.76, symbol: "lock.fill")
            }
            .padding(.bottom, 26)
            Text("No Accounts").font(.system(.title3, design: .rounded).bold())
            Text("Scan a QR code or paste a link\nto get your first code.")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
            Button { showingAddAccount = true } label: {
                Label("Add account", systemImage: "plus").fontWeight(.semibold).padding(.horizontal, 8)
            }
            .buttonStyle(.glassProminent)
            .tint(CardColorModel.accent(for: 7))
            .controlSize(.large)
            .padding(.top, 22)
        }
        .padding(.bottom, 30)
        .frame(maxHeight: .infinity)
    }

    private var noResults: some View {
        VStack(spacing: 0) {
            PastelOrb(colorIndex: 7, size: 72, progress: 0.76, symbol: "magnifyingglass").padding(.bottom, 18)
            Text("No Results").font(.system(.title3, design: .rounded).bold())
            Text("No accounts match \"\(searchText)\"")
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 30)
        .frame(maxHeight: .infinity)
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

/// Cards dissolve at an edge only while there is more to scroll that way.
/// Owns its state, so reaching an edge updates the mask alone and not every card.
private struct EdgeFade: ViewModifier {
    private struct Edges: Equatable {
        var above = false
        var below = false
    }

    @State private var edges = Edges()

    func body(content: Content) -> some View {
        content
            // Bools, not the offset: this fires only when an edge is reached or left
            .onScrollGeometryChange(for: Edges.self) { geometry in
                Edges(above: geometry.visibleRect.minY > 4,
                      below: geometry.visibleRect.maxY < geometry.contentSize.height - 4)
            } action: { _, new in
                withAnimation(.easeOut(duration: 0.2)) { edges = new }
            }
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(edges.above ? 0 : 1), .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: 18)
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(edges.below ? 0 : 1)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 26)
                }
            }
    }
}

/// Two equal columns. Not `LazyVGrid`, which would bring the stutter back, and not `Grid`,
/// whose explicit rows would rebuild tiles whenever a search shifts them.
private struct TileGrid: Layout {
    let spacing: CGFloat

    private func columnWidth(_ total: CGFloat) -> CGFloat { (total - spacing) / 2 }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = CGFloat((subviews.count + 1) / 2)
        return CGSize(width: proposal.width ?? 320,
                      height: max(0, rows * (AccountTileView.height + spacing) - spacing))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = columnWidth(bounds.width)
        for (index, tile) in subviews.enumerated() {
            tile.place(
                at: CGPoint(x: bounds.minX + CGFloat(index % 2) * (width + spacing),
                            y: bounds.minY + CGFloat(index / 2) * (AccountTileView.height + spacing)),
                proposal: ProposedViewSize(width: width, height: AccountTileView.height)
            )
        }
    }
}
