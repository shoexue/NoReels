import SwiftUI
import Combine
import WebKit

private enum SocialPlatform: String, CaseIterable, Identifiable {
    case instagram = "Instagram", youtube = "YouTube", tiktok = "TikTok"
    case snapchat = "Snapchat", x = "X", facebook = "Facebook"

    var id: String { rawValue }
    var available: Bool { self == .instagram || self == .youtube }
    var symbol: String {
        switch self {
        case .instagram: "camera"
        case .youtube: "play.rectangle.fill"
        case .tiktok: "music.note"
        case .snapchat: "message.fill"
        case .x: "xmark"
        case .facebook: "f.cursive"
        }
    }
    var color: Color {
        switch self {
        case .instagram: Color(red: 0.75, green: 0.23, blue: 0.49)
        case .youtube: .red
        case .tiktok, .x: .primary
        case .snapchat: .orange
        case .facebook: .blue
        }
    }
}

private struct PlatformIcon: View {
    let platform: SocialPlatform
    var size: CGFloat = 56
    var body: some View {
        Image(systemName: platform.symbol)
            .font(.system(size: size * 0.43, weight: .semibold))
            .foregroundStyle(platform.color)
            .frame(width: size, height: size)
            .background(platform.color.opacity(0.11), in: RoundedRectangle(cornerRadius: size * 0.27))
            .accessibilityHidden(true)
    }
}

@MainActor
struct ContentView: View {
    private enum Tab { case home, blocking, profile }
    @State private var tab: Tab = .home
    @State private var active: SocialPlatform?
    @StateObject private var instagram = BrowserController(loadImmediately: false)
    @StateObject private var youtube = YouTubeController(loadImmediately: false)
    @AppStorage("quietInbox.selectedPlatforms.v5") private var selection = "Instagram,YouTube"
    @AppStorage("quietInbox.checkInDays.v5") private var checkInDays = ""
    @AppStorage("quietInbox.displayName.v5") private var name = ""
    @State private var showingApps = false
    @State private var confirmClear = false
    @State private var clearing = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var now = Date()

    private var selected: Set<SocialPlatform> {
        Set(selection.split(separator: ",").compactMap { SocialPlatform(rawValue: String($0)) }.filter(\.available))
    }
    private var streak: StreakDays { StreakDays(stored: checkInDays) }

    var body: some View {
        Group {
            if let active {
                if active == .instagram {
                    InstagramView(browser: instagram, goHome: { instagram.webView.pauseAllMediaPlayback(completionHandler: nil); self.active = nil })
                } else if active == .youtube {
                    YouTubeScreen(browser: youtube, goHome: { youtube.webView.pauseAllMediaPlayback(completionHandler: nil); self.active = nil })
                }
            } else {
                TabView(selection: $tab) {
                    NavigationStack { home }
                        .tabItem { Label("Home", systemImage: "house") }.tag(Tab.home)
                    NavigationStack {
                        BlockingView(instagram: instagram, youtube: youtube, platforms: selected,
                                     openPlatform: open, customize: { showingApps = true })
                    }
                    .tabItem { Label("Blocking", systemImage: "shield") }.tag(Tab.blocking)
                    NavigationStack { profile }
                        .tabItem { Label("Profile", systemImage: "person.crop.circle") }.tag(Tab.profile)
                }
            }
        }
        .tint(Color(red: 0.13, green: 0.43, blue: 0.35))
        .disabled(clearing)
        .sheet(isPresented: $showingApps) { picker }
        .onChange(of: scenePhase) { _, phase in if phase == .active { now = Date() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in now = Date() }
        .confirmationDialog("Clear website data?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear data and sign out", role: .destructive) { clearWebsiteData() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This signs you out of Instagram and YouTube. Your app selection, filter choices and check-ins are preserved, but Instagram returns to sign-in mode.")
        }
    }

    private func open(_ platform: SocialPlatform) {
        guard !clearing, platform.available, selected.contains(platform) else { return }
        if platform == .instagram { instagram.prepareToOpen() }
        if platform == .youtube { youtube.prepareToOpen() }
        active = platform
    }

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                streakCard
                VStack(alignment: .leading, spacing: 15) {
                    HStack {
                        Text("Your apps").font(.title2.bold())
                        Spacer()
                        Button { showingApps = true } label: {
                            Label("Edit", systemImage: "slider.horizontal.3")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(SocialPlatform.allCases.filter { selected.contains($0) }) { platform in
                            Button { open(platform) } label: {
                                VStack(alignment: .leading, spacing: 13) {
                                    HStack {
                                        PlatformIcon(platform: platform)
                                        Spacer()
                                        Image(systemName: "arrow.up.right").font(.caption.weight(.semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                    Text(platform.rawValue).font(.headline).foregroundStyle(.primary)
                                    Text(status(for: platform)).font(.caption).foregroundStyle(.secondary)
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .frame(minHeight: 138)
                                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
                            }
                            .buttonStyle(.plain)
                        }
                        Button { showingApps = true } label: {
                            VStack(spacing: 10) {
                                Image(systemName: "plus").font(.title2.weight(.medium))
                                Text("Add apps").font(.subheadline.weight(.medium))
                            }
                            .frame(maxWidth: .infinity, minHeight: 138)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Color(red: 0.13, green: 0.43, blue: 0.35))
                    }
                }
                if selected.contains(.instagram) && !instagram.protectionEnabled {
                    VStack(alignment: .leading, spacing: 9) {
                        Label("Finish setting up Instagram", systemImage: "shield")
                            .font(.headline)
                        Text("Sign in to Instagram, then enable its filters in Blocking.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Button("Open blocking settings") { tab = .blocking }
                            .font(.subheadline.weight(.semibold))
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
                }
            }
            .padding(20)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Quiet Inbox")
    }

    private func status(for platform: SocialPlatform) -> String {
        switch platform {
        case .instagram: instagram.protectionEnabled ? "Filters on" : "Sign-in mode"
        case .youtube: (youtube.blockShorts || youtube.blockRecommendations) ? "Filters on" : "Filters off"
        default: "Not available"
        }
    }

    private var streakCard: some View {
        let marked = streak.contains(now)
        let count = streak.current(on: now)
        return VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Current streak").font(.subheadline.weight(.medium)).foregroundStyle(.white.opacity(0.76))
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(count)").font(.system(size: 52, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(count == 1 ? "day" : "days").font(.title3)
                    }
                    .foregroundStyle(.white)
                }
                Spacer()
                Image(systemName: "flame.fill").font(.system(size: 34, weight: .medium)).foregroundStyle(.yellow)
                    .accessibilityHidden(true)
            }
            WeekStrip(streak: streak, now: now, lightInk: true)
            Button {
                var updated = streak
                updated.toggle(now)
                checkInDays = updated.stored
            } label: {
                Label(marked ? "Checked in today" : "I stayed within my limits today",
                      systemImage: marked ? "checkmark.circle.fill" : "checkmark.circle")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(Color(red: 0.13, green: 0.37, blue: 0.29))
                    .background(.white, in: RoundedRectangle(cornerRadius: 13))
            }
            .buttonStyle(.plain)
            .accessibilityHint(marked ? "Tap to undo today's check-in" : "Manually record today's progress")
        }
        .padding(22)
        .background(Color(red: 0.12, green: 0.35, blue: 0.28), in: RoundedRectangle(cornerRadius: 25))
    }

    private var picker: some View {
        NavigationStack {
            List {
                Section {
                    Button(selected.count == SocialPlatform.allCases.filter(\.available).count ? "Deselect all" : "Select all available") {
                        selection = selected.count == SocialPlatform.allCases.filter(\.available).count ? "" :
                            SocialPlatform.allCases.filter(\.available).map(\.rawValue).joined(separator: ",")
                    }
                    ForEach(SocialPlatform.allCases.filter(\.available)) { platform in
                        Button {
                            var items = selected
                            if items.contains(platform) { items.remove(platform) } else { items.insert(platform) }
                            selection = SocialPlatform.allCases.filter { items.contains($0) }.map(\.rawValue).joined(separator: ",")
                        } label: {
                            HStack(spacing: 12) {
                                PlatformIcon(platform: platform, size: 42)
                                Text(platform.rawValue).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: selected.contains(platform) ? "checkmark.circle.fill" : "circle")
                                    .font(.title3).foregroundStyle(selected.contains(platform) ? Color.accentColor : Color.secondary)
                            }
                        }.buttonStyle(.plain)
                            .accessibilityAddTraits(selected.contains(platform) ? .isSelected : [])
                    }
                } header: { Text("Available") } footer: { Text("Selected apps appear on your Home tab.") }
                Section("Planned platforms") {
                    ForEach(SocialPlatform.allCases.filter { !$0.available }) { platform in
                        HStack {
                            PlatformIcon(platform: platform, size: 42)
                            Text(platform.rawValue)
                            Spacer()
                            Text("Not yet supported").font(.caption).foregroundStyle(.secondary)
                        }.foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Choose apps")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingApps = false } } }
        }
    }

    private var profile: some View {
        List {
            Section {
                HStack(spacing: 15) {
                    Image(systemName: "person.crop.circle.fill").font(.system(size: 56))
                        .foregroundStyle(Color(red: 0.13, green: 0.43, blue: 0.35))
                    VStack(alignment: .leading, spacing: 5) {
                        TextField("Your name", text: $name).font(.headline)
                        Text("Local profile").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(.vertical, 8)
            }
            Section("Your progress") {
                LabeledContent("Current streak", value: "\(streak.current(on: now)) days")
                LabeledContent("Best streak", value: "\(streak.longest) days")
                LabeledContent("Total check-ins", value: "\(streak.count)")
                Text("Your streak is based on consecutive daily check-ins. Quiet Inbox cannot verify usage outside this app.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("App preferences") {
                Button("Choose apps") { showingApps = true }
                Button("Content blocking") { tab = .blocking }
                Button("Clear website data", role: .destructive) { confirmClear = true }
            }
            Section("Privacy & replacement") {
                Text("Your profile, filters and check-ins are stored locally. Instagram and YouTube handle their own sign-ins.")
                Text("Once you're happy with the web experience, you can uninstall the original apps. Some native functions may not be available here.")
                    .foregroundStyle(.secondary)
            }.font(.subheadline)
        }
        .navigationTitle("Profile")
    }

    private func clearWebsiteData() {
        clearing = true
        instagram.resetSession()
        youtube.resetSession()
        WKWebsiteDataStore.default().removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast) {
            Task { @MainActor in clearing = false }
        }
    }
}

private struct WeekStrip: View {
    let streak: StreakDays
    let now: Date
    var lightInk: Bool = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(-6...0, id: \.self) { offset in
                if let date = Calendar.current.date(byAdding: .day, value: offset, to: now) {
                    VStack(spacing: 7) {
                        Text(date.formatted(.dateTime.weekday(.narrow))).font(.caption.weight(.medium))
                            .foregroundStyle(lightInk ? Color.white.opacity(0.75) : Color.secondary)
                        Image(systemName: streak.contains(date) ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 22))
                            .foregroundStyle(streak.contains(date) ? Color.yellow : Color.white.opacity(0.43))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("\(date.formatted(date: .abbreviated, time: .omitted)), \(streak.contains(date) ? "checked in" : "not checked in")")
                }
            }
        }
    }
}

@MainActor
private struct BlockingView: View {
    @ObservedObject var instagram: BrowserController
    @ObservedObject var youtube: YouTubeController
    let platforms: Set<SocialPlatform>
    let openPlatform: (SocialPlatform) -> Void
    let customize: () -> Void
    @State private var confirmSignIn = false

    private struct Feature: Identifiable {
        let id: String
        let name: String
        let symbol: String
        init(_ id: String, _ name: String, _ symbol: String) {
            self.id = id; self.name = name; self.symbol = symbol
        }
    }
    private let features = [
        Feature("homePosts", "Block home posts", "house"), Feature("stories", "Block stories", "circle.dashed"),
        Feature("reels", "Block reels", "play.rectangle"), Feature("explore", "Block search / Explore", "magnifyingglass"),
        Feature("profiles", "Block profiles", "person.crop.circle")
    ]

    var body: some View {
        List {
            if platforms.isEmpty {
                ContentUnavailableView("No apps selected", systemImage: "square.grid.2x2", description: Text("Choose apps to configure their content filters."))
                Button("Choose apps", action: customize)
            }
            if platforms.contains(.instagram) {
                Section {
                    if !instagram.protectionEnabled {
                        Text("Sign-in mode: filters are currently off. Sign in first, then enable blocking.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Open Instagram to sign in") { openPlatform(.instagram) }
                        Button("Enable Instagram filters") { instagram.enableMessagingMode() }
                            .fontWeight(.semibold)
                    } else {
                        Label("Filters enabled", systemImage: "checkmark.shield").foregroundStyle(.green)
                    }
                    ForEach(features) { feature in
                        Toggle(isOn: Binding(
                            get: { !instagram.allowedFeatures.contains(feature.id) },
                            set: { blocked in
                                var allowed = instagram.allowedFeatures
                                if blocked { allowed.remove(feature.id) } else { allowed.insert(feature.id) }
                                instagram.applyFeatures(allowed)
                            }
                        )) { Label(feature.name, systemImage: feature.symbol) }
                    }
                    Label("Messages are always available", systemImage: "paperplane").font(.footnote).foregroundStyle(.secondary)
                    if instagram.protectionEnabled { Button("Return to sign-in mode") { confirmSignIn = true } }
                    Button("Block all optional Instagram content") { instagram.applyFeatures([]) }
                } header: { Label("Instagram", systemImage: "camera") }
                footer: { Text("ON blocks a feature; OFF allows it. Home and Messages remain available. Changes apply next time you open Instagram.") }
            }
            if platforms.contains(.youtube) {
                Section {
                    Toggle("Shorts", isOn: Binding(get: { youtube.blockShorts }, set: { youtube.setFilters(shorts: $0, recommendations: youtube.blockRecommendations) }))
                    Toggle("Home and watch recommendations", isOn: Binding(get: { youtube.blockRecommendations }, set: { youtube.setFilters(shorts: youtube.blockShorts, recommendations: $0) }))
                } header: { Label("YouTube", systemImage: "play.rectangle") }
                footer: { Text("Search, subscriptions and ordinary video playback remain available. Changes apply next time you open YouTube.") }
            }
        }
        .navigationTitle("Blocking")
        .confirmationDialog("Turn off Instagram filters for sign-in?", isPresented: $confirmSignIn, titleVisibility: .visible) {
            Button("Enter sign-in mode", role: .destructive) { instagram.signInMode() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Return here to enable filters after signing in.") }
    }
}

@MainActor
private struct InstagramView: View {
    @ObservedObject var browser: BrowserController
    let goHome: () -> Void
    @State private var showingProfile = false
    @State private var username = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button(action: goHome) {
                    Label("Apps", systemImage: "chevron.left")
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 36)
                }
                .accessibilityLabel("Return to all apps")
                Spacer()
                if browser.protectionEnabled {
                    Menu {
                        Button("Messages", systemImage: "paperplane") { browser.openInbox() }
                        Button("Home", systemImage: "house") { browser.openHome() }
                        if browser.allowedFeatures.contains("reels") { Button("Reels", systemImage: "play.rectangle") { browser.openFeature("reels") } }
                        if browser.allowedFeatures.contains("explore") { Button("Search / Explore", systemImage: "magnifyingglass") { browser.openFeature("explore") } }
                        if browser.allowedFeatures.contains("profiles") { Button("Open profile", systemImage: "person.crop.circle") { showingProfile = true } }
                        Button("Reload", systemImage: "arrow.clockwise") { browser.reload() }
                    } label: { Image(systemName: "ellipsis").frame(width: 44, height: 36) }
                        .accessibilityLabel("Instagram navigation")
                } else {
                    Button { browser.reload() } label: { Image(systemName: "arrow.clockwise").frame(width: 44, height: 36) }
                        .accessibilityLabel("Reload Instagram")
                }
            }
            .padding(.leading, 14)
            .foregroundStyle(.primary)
            Divider()

            ZStack {
                BrowserView(webView: browser.webView)
                if let error = browser.errorMessage {
                    VStack(spacing: 14) {
                        Text(error).multilineTextAlignment(.center)
                        Button("Try again") { browser.openHome() }.buttonStyle(.borderedProminent)
                    }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(uiColor: .systemBackground))
                } else if browser.isSwitchingMode {
                    // Hide an intermediate unfiltered feed while protected navigation settles.
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(uiColor: .systemBackground))
                }
            }
        }
        .background(Color(uiColor: .systemBackground))
        .alert("Open profile", isPresented: $showingProfile) {
            TextField("Instagram username", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Open") { browser.openFeature("profiles", username: username) }
            Button("Cancel", role: .cancel) {}
        }
    }
}
