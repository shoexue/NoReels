import SwiftUI

@MainActor
struct YouTubeScreen: View {
    @ObservedObject var browser: YouTubeController
    let goHome: () -> Void
    @State private var showingSearch = false
    @State private var query = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: goHome) {
                    Label("Apps", systemImage: "chevron.left")
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 36)
                }
                .accessibilityLabel("Return to all apps")
                Spacer()
                Menu {
                    Button("Previous page", systemImage: "arrow.uturn.backward") { browser.back() }
                    Button("Home", systemImage: "house") { browser.openHome() }
                    Button("Search", systemImage: "magnifyingglass") { showingSearch = true }
                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 36) }
                    .accessibilityLabel("YouTube navigation")
            }
            .padding(.leading, 14)
            .foregroundStyle(.primary)
            Divider()
            ZStack {
                BrowserView(webView: browser.webView)
                if let error = browser.errorMessage {
                    VStack(spacing: 16) {
                        Text(error).multilineTextAlignment(.center)
                        Button("Try again") { browser.openHome() }.buttonStyle(.borderedProminent)
                    }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(uiColor: .systemBackground))
                }
            }
        }
        .background(Color(uiColor: .systemBackground))
        .alert("Search YouTube", isPresented: $showingSearch) {
            TextField("Search", text: $query)
            Button("Search") { browser.search(query) }
            Button("Cancel", role: .cancel) {}
        }
    }
}
