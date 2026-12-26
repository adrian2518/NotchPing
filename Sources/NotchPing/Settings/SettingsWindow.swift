import AppKit
import ApplicationServices
import NotchPingCore
import ServiceManagement
import SwiftUI

/// What the settings window needs from the app: permission and launch-at-login state, and actions.
@MainActor
final class SettingsControls: ObservableObject {
    @Published var hasDiskAccess = false
    @Published var hasAccessibility = false
    @Published var launchAtLogin = false
    @Published var launchNeedsApproval = false

    var diskAccessProvider: () -> Bool = { false }
    var sendTest: () -> Void = {}
    var clearAll: () -> Void = {}

    func refresh() {
        hasDiskAccess = diskAccessProvider()
        hasAccessibility = Permissions.hasAccessibility
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled || status == .requiresApproval
        launchNeedsApproval = status == .requiresApproval
    }

    /// Returns an error message if it failed.
    func setLaunchAtLogin(_ on: Bool) -> String? {
        defer { refresh() }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch {
            return Self.explain(error as NSError)
        }
    }

    /// Turns ServiceManagement errors into something actionable.
    static func explain(_ error: NSError) -> String {
        // EPERM: another copy of NotchPing (other signature, e.g. a local build) owns the login item
        if error.domain == NSPOSIXErrorDomain && error.code == Int(EPERM) {
            return String(
                localized:
                    "Another copy of NotchPing is already set to open at login. Turn it off in that copy, or remove it in System Settings → General → Login Items, then try again."
            )
        }
        return error.localizedDescription
    }

    func requestAccessibility() { Permissions.requestAccessibility() }

    func open(_ url: String) { Permissions.open(url) }
}

@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let settings: Settings
    private let model: NotchModel
    private let controls: SettingsControls
    private var refreshTimer: Timer?

    init(settings: Settings, model: NotchModel, controls: SettingsControls) {
        self.settings = settings
        self.model = model
        self.controls = controls
    }

    var isVisible: Bool { window?.isVisible == true }

    func show() {
        controls.refresh()
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView(settings: settings, model: model, controls: controls))
            let w = NSWindow(contentViewController: hosting)
            w.title = "NotchPing"
            w.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.toolbarStyle = .unified
            w.setContentSize(NSSize(width: 720, height: 500))
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        // permissions can change in System Settings while the window is open
        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.window?.isVisible == true { self.controls.refresh() } else { self.refreshTimer?.invalidate() }
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

// MARK: - View

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, notifications, notch, calls, apps, permissions, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return String(localized: "General")
        case .notifications: return String(localized: "Notifications")
        case .notch: return String(localized: "Notch")
        case .calls: return String(localized: "Calls")
        case .apps: return String(localized: "Apps")
        case .permissions: return String(localized: "Permissions")
        case .about: return String(localized: "About")
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .notifications: return "bell.badge"
        case .notch: return "rectangle.topthird.inset.filled"
        case .calls: return "phone"
        case .apps: return "square.grid.2x2"
        case .permissions: return "lock.shield"
        case .about: return "info.circle"
        }
    }

    var color: Color {
        switch self {
        case .general: return .gray
        case .notifications: return .red
        case .notch: return .indigo
        case .calls: return .green
        case .apps: return .blue
        case .permissions: return .orange
        case .about: return .secondary
        }
    }
}

struct SettingsView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: NotchModel
    @ObservedObject var controls: SettingsControls
    @State private var section: SettingsPane?

    init(settings: Settings, model: NotchModel, controls: SettingsControls, initial: SettingsPane = .general) {
        self.settings = settings
        self.model = model
        self.controls = controls
        _section = State(initialValue: initial)
    }

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, selection: $section) { s in
                Label {
                    Text(s.title)
                } icon: {
                    Image(systemName: s.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(s.color.gradient))
                }
                .badge(s == .permissions && (!controls.hasDiskAccess || !controls.hasAccessibility) ? Text("!") : nil)
                .tag(s)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 190, max: 220)
        } detail: {
            Group {
                switch section ?? .general {
                case .general: GeneralPane(settings: settings, model: model, controls: controls)
                case .notifications: NotificationsPane(settings: settings)
                case .notch: NotchPane(settings: settings)
                case .calls: CallsPane(settings: settings, model: model)
                case .apps: AppsPane(settings: settings)
                case .permissions: PermissionsPane(controls: controls)
                case .about: AboutPane(model: model, controls: controls)
                }
            }
            .formStyle(.grouped)
            .navigationTitle((section ?? .general).title)
        }
    }
}

/// Mode picker with its explanation.
private struct ModePicker: View {
    let title: LocalizedStringKey
    @Binding var mode: NotchMode

    var body: some View {
        Picker(title, selection: $mode) {
            ForEach(NotchMode.allCases, id: \.self) { Text($0.label).tag($0) }
        }
    }
}

private extension NotchMode {
    var explanation: String {
        switch self {
        case .normal: return String(localized: "Notifications pop up in the notch and add to the counter.")
        case .silent: return String(localized: "No popup: notifications are kept and add to the counter.")
        case .privacy: return String(localized: "Like “No popup”, and the text stays hidden until you click it.")
        case .paused: return String(localized: "Kept silently, with no popup and no counter.")
        }
    }
}

private struct GeneralPane: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: NotchModel
    @ObservedObject var controls: SettingsControls
    @State private var launchError: String?

    var body: some View {
        Form {
            Section {
                ModePicker(title: "Mode", mode: $settings.manualMode)
                    .pickerStyle(.segmented)
                    .labelsHidden()
            } header: {
                Text("Mode")
            } footer: {
                Text(settings.manualMode.explanation).foregroundStyle(.secondary)
            }

            Section("Startup") {
                Toggle(
                    "Open at login",
                    isOn: Binding(
                        get: { controls.launchAtLogin },
                        set: { launchError = controls.setLaunchAtLogin($0) }))
                if controls.launchNeedsApproval {
                    Label("Approve it in System Settings → General → Login Items.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
                if let launchError {
                    Text(launchError).foregroundStyle(.red).font(.callout)
                }
            }

            Section {
                Toggle("Show in the menu bar", isOn: $settings.showMenuBarIcon)
                Toggle("Show in the Dock", isOn: $settings.showInDock)
            } header: {
                Text("Icon")
            } footer: {
                Text(
                    settings.showMenuBarIcon || settings.showInDock
                        ? String(localized: "Opening NotchPing from Applications or Spotlight always brings back this window.")
                        : String(
                            localized:
                                "Without icons NotchPing keeps working in the notch. To come back to this window, open it from Applications or Spotlight."
                        )
                )
                .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Save history to disk", isOn: $settings.saveHistory)
            } header: {
                Text("History")
            } footer: {
                Text("Up to 50 notifications from the last 3 days, only on this Mac. Turning it off deletes the file.")
                    .foregroundStyle(.secondary)
            }

            Section("Actions") {
                HStack {
                    Button("Send test notification", action: controls.sendTest)
                    Spacer()
                    Button("Clear all", role: .destructive, action: controls.clearAll)
                        .disabled(model.items.isEmpty)
                }
                HStack {
                    Spacer()
                    Button("Quit NotchPing") { NSApp.terminate(nil) }
                }
            }
        }
    }
}

private struct NotificationsPane: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section {
                Toggle("Hide native banners", isOn: $settings.hideNativeBanners)
            } footer: {
                Text("When NotchPing shows a notification, the macOS banner does not appear. Needs the Accessibility permission.")
                    .foregroundStyle(.secondary)
            }

            Section("Buttons and quick reply") {
                LabeledContent("Reply") {
                    Text("WhatsApp, Telegram, Messages and other apps with replies")
                        .foregroundStyle(.secondary)
                }
                LabeledContent("Other buttons") {
                    Text("Snooze, Done… whatever the notification offers")
                        .foregroundStyle(.secondary)
                }
                Text(
                    "Buttons last about 20 s after the notification arrives, or while you look at it or reply from the notch. Calls, permission prompts and verifications keep their native banner."
                )
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
    }
}

private struct NotchPane: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Form {
            Section {
                Toggle("Show app icons", isOn: $settings.showAppIcons)
                Toggle("Keep them after opening the notch", isOn: $settings.keepAppIcons)
                    .disabled(!settings.showAppIcons)
            } header: {
                Text("Icons on the left side")
            } footer: {
                Text(
                    settings.keepAppIcons
                        ? String(localized: "Shows the icons of every app in the list, even if already seen. Seen ones are dimmed.")
                        : String(localized: "Shows the icons of apps with unread notifications; they go away when you open the notch.")
                )
                .foregroundStyle(.secondary)
            }
        }
    }
}

private struct CallsPane: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: NotchModel

    var body: some View {
        Form {
            Section {
                LabeledContent("Now") {
                    if model.inCall {
                        Label(
                            model.callApps.isEmpty
                                ? String(localized: "In a call")
                                : String(localized: "In a call · \(model.callApps.joined(separator: ", "))"),
                            systemImage: "phone.fill"
                        )
                        .foregroundStyle(.green)
                    } else {
                        Text("No call").foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Toggle("Detect calls automatically", isOn: $settings.autoDetectCalls)
                Toggle("I'm in a call (manual)", isOn: $settings.manualInCall)
            } footer: {
                Text("A call is when an app is using the microphone or the camera (Teams, Zoom, Meet, FaceTime…).")
                    .foregroundStyle(.secondary)
            }

            Section {
                ModePicker(title: "Mode during calls", mode: $settings.callMode)
            } footer: {
                Text(settings.callMode.explanation).foregroundStyle(.secondary)
            }
        }
    }
}

private struct AppsPane: View {
    @ObservedObject var settings: Settings
    @State private var newApp = ""

    private var known: [(id: String, name: String)] {
        settings.knownApps
            .map { (id: $0.key, name: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        Form {
            Section {
                if known.isEmpty {
                    Text("No notifications from any app yet.").foregroundStyle(.secondary)
                }
                ForEach(known, id: \.id) { app in
                    Picker(
                        selection: Binding(
                            get: { settings.rules[app.id] ?? .normal },
                            set: { settings.setRule($0, for: app.id) })
                    ) {
                        ForEach(AppRule.allCases, id: \.self) { Text($0.label).tag($0) }
                    } label: {
                        HStack(spacing: 8) {
                            AppRowIcon(id: app.id)
                            Text(app.name)
                        }
                    }
                }
            } header: {
                Text("Per-app rules")
            } footer: {
                Text("“Mute” drops that app's notifications (always, or only during calls).")
                    .foregroundStyle(.secondary)
            }

            Section("Add app") {
                HStack {
                    TextField("App", text: $newApp, prompt: Text("Name or bundle id (e.g. com.microsoft.teams2)"))
                        .labelsHidden()
                        .onSubmit(add)
                    Button("Add", action: add)
                        .disabled(newApp.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func add() {
        let text = newApp.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        let id = text.contains(".") ? text : text.lowercased()
        settings.learn(id: id, name: AppInfo.resolve(bundleID: id)?.name ?? text)
        newApp = ""
    }
}

private struct AppRowIcon: View {
    let id: String
    var body: some View {
        if let icon = AppInfo.resolve(bundleID: id)?.icon {
            Image(nsImage: icon).resizable().frame(width: 20, height: 20)
        } else {
            Image(systemName: "app.dashed").frame(width: 20, height: 20).foregroundStyle(.secondary)
        }
    }
}

private struct PermissionsPane: View {
    @ObservedObject var controls: SettingsControls

    var body: some View {
        Form {
            Section {
                PermissionRow(
                    granted: controls.hasAccessibility,
                    title: "Accessibility",
                    detail:
                        "See notifications instantly, hide the native banner and use its buttons. On macOS 27.3 it is under Privacy & Security → “System & App Protection Override”."
                ) {
                    Button("Request permission") { controls.requestAccessibility() }
                    Button("Open Settings") { controls.open(Permissions.privacyURL) }
                }
                PermissionRow(
                    granted: controls.hasDiskAccess,
                    title: "Full Disk Access",
                    detail:
                        "Read the system notification database: fills in the source app and recovers notifications that arrive without a banner."
                ) {
                    Button("Open Settings") { controls.open(Permissions.fullDiskAccessURL) }
                }
            } footer: {
                Text("Without these permissions NotchPing keeps working with what it can. The status updates by itself.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct PermissionRow<Actions: View>: View {
    let granted: Bool
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 18))
                .foregroundStyle(granted ? .green : .orange)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if !granted {
                    HStack { actions() }.padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
            Text(granted ? String(localized: "Granted") : String(localized: "Missing"))
                .font(.callout.weight(.medium))
                .foregroundStyle(granted ? .green : .orange)
        }
        .padding(.vertical, 4)
    }
}

private struct AboutPane: View {
    @ObservedObject var model: NotchModel
    @ObservedObject var controls: SettingsControls

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable().frame(width: 56, height: 56)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("NotchPing").font(.title2.weight(.semibold))
                        Text("Your notifications in the notch").foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section("Local server") {
                LabeledContent("Address", value: "127.0.0.1:\(NotchPingConfig.port)")
                LabeledContent("Send a notification") {
                    Text(verbatim: "notch \"Title\" \"Body\"").font(.system(.body, design: .monospaced)).textSelection(.enabled)
                }
            }
            Section("Status") {
                LabeledContent("Notifications in the list", value: "\(model.items.count)")
                LabeledContent("Effective mode", value: model.effectiveMode.label)
            }
        }
    }
}
