# Quiet Inbox v0.6

A native SwiftUI and WebKit social-media wellbeing prototype. This is an
independent app, not affiliated with Instagram, YouTube or their owners.

## Run

1. Unzip and open `QuietInbox.xcodeproj` in Xcode.
2. Select the QuietInbox scheme and your iPhone simulator (iOS 17+).
3. Press Cmd+R. No Expo, CocoaPods, backend or third-party dependencies.
4. On physical hardware choose your development team in Signing & Capabilities.

## v0.6 Instagram navigation fix

Instagram opens Home on first launch and after settings changes rather than
opening DMs. Home remains a permitted route even when all optional content is
blocked. The script hides individual restricted tabs instead of removing the
entire bottom navigation row. Home, Messages and any permitted feature remain
navigable; Search supports both /explore and /search route families. The compact
overflow menu provides a fallback when Instagram's website does not render
its own navigation on a specific page. Blocking switches now explicitly say
"Block" (ON blocks; OFF allows). Opening Instagram again without changing
settings preserves the current session/page.

The Home page's feed and story elements are filtered separately from the
Home route. Actual website markup may differ and still needs simulator
validation. No new third-party dependencies.

## v0.5 app structure

- Home: pick the apps to show; launch selected platforms directly. Both
  Instagram and YouTube are supported. TikTok, Snapchat, X and Facebook are
  visible in the picker as planned integrations and cannot be selected yet.
- Blocking: settings live in a separate tab, not on top of the websites.
  Switches mean **block** (ON means restricted). Settings apply on the next
  opening of each browser. Instagram initially uses sign-in mode on a fresh
  installation. Open Instagram and sign in; return to Blocking and choose
  **Enable Instagram filters**. Existing v0.3/v0.4 preferences are preserved.
- Profile: optional local name, current and longest streak, number of
  check-ins, website data reset and app selection.
- Streak: manually check in on days you stayed within your limits. Tap again
  to undo today's entry. A streak counts consecutive calendar days; yesterday's
  streak remains until today's check-in deadline. Check-ins are self-reported,
  not device usage or proof of abstinence. No need to use social media to earn
  one. Dates and selection are saved locally.
- Browsers: compact return-to-apps control and an overflow navigation menu,
  with no in-browser settings banner, custom site header or persistent search
  bar. The WebKit content area displays the original mobile website. A loading
  state may briefly cover Instagram during protected navigation for safety.
  Website sessions persist while switching apps. Clearing website data signs
  out both platforms and returns Instagram to sign-in mode.

## Architecture and limitations

- `App/ContentView.swift`: app selection, three tabs, native shell and Instagram view.
- `App/StreakDays.swift`: persisted calendar-day check-ins and streak calculation.
- `App/YouTubeScreen.swift`: minimal YouTube browser chrome.
- `Browser/BrowserController.swift`: Instagram navigation and login mode.
- `Browser/YouTubeController.swift`: separate YouTube settings, navigation and session.
- `Filtering/RoutePolicy.swift` and `Resources/instagram-policy.json`: native and
  web Instagram navigation rules.
- `Resources/filter.js` and `Resources/youtube-filter.js`: bundled, original JS
  filters, no private APIs, network proxy, injected native bridge or credential access.

Instagram's protected mode always permits messages. Switches allow/block
home posts, Stories, Reels, Explore and profiles. YouTube has Shorts and
home/watch recommendation filters; search and ordinary video playback should
remain available. Visual hiding depends on the website markup and may miss
some content. Login and features may differ from the native apps, and Google
may restrict sign-in in embedded browsers. Original apps are not blocked,
modified or uninstalled by this app.

## Validation

```sh
node --test Tests/*.test.cjs
# On a Mac with Swift installed:
swiftc QuietInbox/App/StreakDays.swift Tests/StreakDaysTests.swift -o /tmp/quiet-streak-tests
/tmp/quiet-streak-tests
swiftc QuietInbox/Filtering/RoutePolicy.swift Tests/RoutePolicyTests.swift -o /tmp/quiet-route-tests
/tmp/quiet-route-tests
xcodebuild -project QuietInbox.xcodeproj -scheme QuietInbox \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

37 JavaScript tests passed in the Linux workspace. No Swift compiler, iOS
SDK or simulator is installed here: run the streak tests and the Xcode build
on macOS. An authenticated session and actual UI rendering have not been
verified here. The app icon remains an unfilled development asset.

Manual checks: select/deselect apps and relaunch; sign into Instagram and
enable filters in Blocking; verify previously working messaging and selected
optional features; confirm web navigation and search in YouTube; go back to
Home and reopen both sites; try both recommendation switches; check in,
undo and relaunch; confirm website-data reset. Do not uninstall original apps
before checking that the web versions support your required functions.
