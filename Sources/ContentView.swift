import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var model: Model
    @ObservedObject var updates: Updates
    let quit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                row("low", help: "low_help", isOn: model.manualOn, set: model.setManual)
                    .font(.headline)
                    .disabled(!model.isReady)
                Text(L("low_help")).font(.caption).opacity(0.8).fixedSize(horizontal: false, vertical: true)
            }
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(status)
                    Text(model.output?.name ?? L("no_output")).opacity(0.75).lineLimit(1)
                }
                .font(.callout)
                Spacer()
                if model.output?.isBluetooth == true {
                    Text(model.latency.map { "\($0) ms" } ?? "– ms")
                        .font(.title.weight(.medium)).monospacedDigit()
                        .contentTransition(.numericText())
                        .animation(.default, value: model.latency)
                }
            }

            if !model.isReady {
                Text(L("setup_help")).font(.caption).opacity(0.8).fixedSize(horizontal: false, vertical: true)
                Button(L("setup")) { model.setUp(true) }.modifier(GlassButton())
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                row("auto", help: "condition", isOn: model.autoOn, set: model.setAuto).disabled(!model.isReady)
                condition(model.autoOn && model.autoMet) { Text(L("airpods")).opacity(0.8) }
            }
            VStack(alignment: .leading, spacing: 6) {
                row("keep", help: "condition", isOn: model.keepAliveOn, set: model.setKeepAlive)
                condition(model.keepAliveOn && model.keepMet) { devices }
            }
            apps
            Text(L("condition")).font(.caption).opacity(0.8).fixedSize(horizontal: false, vertical: true)

            Divider()

            row("login", help: "login_help", isOn: model.loginItem == .enabled, set: model.setLaunchAtLogin)
            if model.loginItem == .requiresApproval {
                Text(L("login_approve")).font(.caption).opacity(0.8)
            }
            HStack {
                Text(L("update_auto")).frame(maxWidth: .infinity, alignment: .leading)
                Picker(L("update_auto"), selection: Binding(get: { updates.schedule }, set: { updates.schedule = $0 })) {
                    ForEach(Updates.Schedule.allCases, id: \.self) { Text(L("update_\($0.rawValue)")) }
                }
                .labelsHidden()
                .fixedSize()
            }
            row("update_install", help: "update_install_help", isOn: updates.installsAutomatically) { updates.installsAutomatically = $0 }
                .disabled(updates.schedule == .never)
            HStack {
                Button(L(updates.isWaiting ? "update_ready" : "update_now"), action: updates.check).modifier(GlassButton())
                Spacer()
                Button(L("quit"), action: quit).modifier(GlassButton())
            }
        }
        .padding(EdgeInsets(top: 56, leading: 22, bottom: 20, trailing: 22))
        .frame(width: 334)
        .fixedSize()
        .modifier(GlassWindow())
        .ignoresSafeArea()
        .help(L("background_help"))
        .environment(\.layoutDirection, isRightToLeft ? .rightToLeft : .leftToRight)
    }

    private func row(_ title: String, help: String, isOn: Bool, set: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: Binding(get: { isOn }, set: set)) {
            Text(L(title)).frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .help(L(help))
    }

    // MARK: Συσκευές ήχου

    /// Σε ποιες συσκευές ισχύει μια αυτόματη λειτουργία, με πράσινη ένδειξη όταν είναι ενεργή τώρα.
    private func condition(_ active: Bool, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 6) {
            Image(systemName: active ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(active ? AnyShapeStyle(.green) : AnyShapeStyle(.primary))
                .opacity(0.8)
                .accessibilityLabel(L(active ? "on" : "off"))
            content()
        }
        .font(.caption)
    }

    private var devices: some View {
        Menu {
            ForEach(deviceChoices, id: \.key) { device in
                Toggle(device.name, isOn: Binding(get: { model.keepDevices[device.key] != nil },
                                                  set: { model.setKeepDevice(device.key, name: device.name, $0) }))
            }
        } label: {
            HStack(spacing: 4) {
                Text(chosenDevices).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .opacity(0.8)
        .help(chosenDevices)
    }

    /// Πρώτα τα AirPods, μετά οι συνδεδεμένες συσκευές και όσες έχουν επιλεγεί αλλά λείπουν τώρα.
    private var deviceChoices: [(key: String, name: String)] {
        var choices = [(key: AudioOutput.airPodsKey, name: L("airpods"))]
        let connected = model.outputs.filter { !$0.isVirtual || $0.key == model.output?.key || model.keepDevices[$0.key] != nil }
        for (key, name) in connected.map({ ($0.key, $0.name) }) + model.keepDevices.sorted(by: { $0.value < $1.value })
        where !choices.contains(where: { $0.key == key }) {
            choices.append((key, name))
        }
        return choices
    }

    private var chosenDevices: String {
        let names = deviceChoices.filter { model.keepDevices[$0.key] != nil }.map(\.name)
        return names.isEmpty ? L("devices") : names.joined(separator: ", ")
    }

    // MARK: Εφαρμογές

    private var apps: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 36, maximum: 36), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
            ForEach(model.watchedIDs.map(WatchedApp.init)) { app in
                AppIcon(app: app, isOpen: model.activeWatchedIDs.contains(app.id)) { model.remove(app.id) }
            }
            Menu {
                ForEach(candidates) { app in
                    Button(app.name) { model.add(app.id) }
                }
                Divider()
                Button(L("choose"), action: chooseApp)
            } label: {
                Image(systemName: "plus").frame(width: 20, height: 20)
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonBorderShape(.circle)
            .modifier(GlassButton())
            // Ίδιο πλαίσιο με τα εικονίδια, που έχουν από κάτω χώρο για την τελεία
            .frame(width: 36, height: 36)
            .frame(height: 42, alignment: .top)
            .help(L("add"))
            .accessibilityLabel(L("add"))
        }
    }

    private var status: String {
        guard model.isReady else { return L("setup_needed") }
        guard let on = model.gameModeOn else { return L("unknown") }
        return L(on ? "on" : "off")
    }

    /// Οι ανοιχτές εφαρμογές που δεν είναι ήδη στη λίστα.
    private var candidates: [WatchedApp] {
        let ids = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap(\.bundleIdentifier)
            .filter { !model.watchedIDs.contains($0) && $0 != Bundle.main.bundleIdentifier }
        return Set(ids).map(WatchedApp.init).sorted { $0.name.localizedCompare($1.name) == .orderedAscending }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.prompt = L("add")
        guard panel.runModal() == .OK else { return }
        panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }.forEach(model.add)
    }
}

/// Εικονίδιο με τελεία όταν η εφαρμογή είναι ανοιχτή και κουμπί αφαίρεσης στο πέρασμα του δείκτη.
private struct AppIcon: View {
    let app: WatchedApp
    let isOpen: Bool
    let remove: () -> Void
    @State private var hovering = false

    var body: some View {
        VStack(spacing: 2) {
            Image(nsImage: app.icon).resizable().frame(width: 36, height: 36)
                .overlay(alignment: .topTrailing) {
                    if hovering {
                        Button(action: remove) {
                            Image(systemName: "minus.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, .red)
                        }
                        .buttonStyle(.plain)
                        .offset(x: 3, y: -3)
                    }
                }
            Circle().fill(.primary).frame(width: 4, height: 4).opacity(isOpen ? 1 : 0)
        }
        .onHover { hovering = $0 }
        .contextMenu { Button(L("remove"), action: remove) }
        .help(app.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.name)
        .accessibilityValue(isOpen ? L("on") : L("off"))
        .accessibilityAction(named: L("remove"), remove)
    }
}

// MARK: - Liquid Glass (με απλή διαφάνεια πριν από το macOS 26)

private struct GlassWindow: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            // Ακολουθεί τις γωνίες του ίδιου του παραθύρου, ώστε να μην εξέχει τίποτα πίσω από το γυαλί.
            content.glassEffect(.regular, in: .rect(corners: .concentric(minimum: 16), isUniform: true))
        } else {
            content.background(.ultraThinMaterial)
        }
    }
}

private struct GlassButton: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) { content.buttonStyle(.glass) } else { content.buttonStyle(.bordered) }
    }
}
