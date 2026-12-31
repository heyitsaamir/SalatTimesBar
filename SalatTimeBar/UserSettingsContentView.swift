//
//  UserSettingsContentView.swift
//  SalatTimeBar
//
//  Created by Aamir Jawaid on 12/6/23.
//

import SwiftUI
import Sparkle

/// The Settings window, laid out like System Settings: a sidebar of pages and, beside it, a
/// large title over grouped cards. Each row has a symbol, a label with an optional line of
/// detail, and its control on the right.
struct UserSettingsContentView: View {
    @State private var page: SettingsPage

    init(userSettings: UserSettings = .shared) {
        // Nothing works until a location is set, so start there on first run.
        _page = State(initialValue: userSettings.address.isEmpty ? .location : .general)
    }

    var body: some View {
        NavigationSplitView {
            SettingsSidebar(page: $page)
                .navigationSplitViewColumnWidth(200)
                .toolbar(removing: .sidebarToggle)
        } detail: {
            SettingsPageView(page: page)
        }
        .onAppear(perform: bringSettingsToFront)
    }
}

/// A menu bar app isn't active when its menu is used, so a window it opens lands behind the
/// frontmost app's windows. Activate, then raise the Settings window once it exists.
func bringSettingsToFront() {
    NSApplication.shared.activate(ignoringOtherApps: true)
    DispatchQueue.main.async {
        let settings = NSApplication.shared.windows.first { $0.identifier?.rawValue.hasPrefix("UserSettings") == true }
        settings?.makeKeyAndOrderFront(nil)
    }
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case general, location, about

    var id: Self { self }

    var title: String {
        switch self {
        case .general: return "General"
        case .location: return "Location"
        case .about: return "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .location: return "location"
        case .about: return "info.circle"
        }
    }
}

private var appVersion: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Unknown"
}

// MARK: - Sidebar

private struct SettingsSidebar: View {
    @Binding var page: SettingsPage

    var body: some View {
        List(SettingsPage.allCases, selection: $page) { page in
            Label(page.title, systemImage: page.symbol)
                .tag(page)
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Salat Times Bar")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Version \(appVersion)")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .controlSize(.small)
            }
            .padding(EdgeInsets(top: 8, leading: 16, bottom: 14, trailing: 14))
        }
    }
}

// MARK: - Pages

private struct SettingsPageView: View {
    let page: SettingsPage

    var body: some View {
        Form {
            switch page {
            case .general:
                GeneralSettings()
            case .location:
                LocationSettings()
            case .about:
                AboutSettings()
            }
        }
        .formStyle(.grouped)
        .safeAreaInset(edge: .top, spacing: 0) {
            Text(page.title)
                .font(.system(size: 22, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EdgeInsets(top: 8, leading: 28, bottom: 0, trailing: 28))
        }
        .navigationTitle(page.title)
    }
}

/// A row label: a symbol, a title, and an optional line of detail under it.
private struct RowLabel: View {
    let symbol: String
    let title: String
    var detail: String = ""

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(.secondary)
                .frame(width: 18)
        }
    }
}

private struct GeneralSettings: View {
    @UserSetting(\.format) var format
    @UserSetting(\.visibleTime) var visibleTime
    @UserSetting(\.salatSchool) var salatSchool

    var body: some View {
        Section("Menu bar") {
            Picker(selection: $format) {
                ForEach(Format.allCases) { format in
                    Text(format.description).tag(format)
                }
            } label: {
                RowLabel(symbol: "textformat", title: "Salat names", detail: "How the menu bar names the salat")
            }
            Picker(selection: $visibleTime) {
                ForEach(VisibleTime.allCases) { time in
                    Text(time.description).tag(time)
                }
            } label: {
                RowLabel(symbol: "clock", title: "Show", detail: format == .Smart ? "Smart picks this for you" : "Which athan the menu bar shows")
            }
            .disabled(format == .Smart)
        }
        Section("Calculation") {
            Picker(selection: $salatSchool) {
                ForEach(SalatSchool.allCases) { school in
                    Text(school.description).tag(school)
                }
            } label: {
                RowLabel(symbol: "sun.haze", title: "Asr method", detail: "Hanafi puts Asr later in the afternoon")
            }
        }
        NotificationSettings()
    }
}

private struct NotificationSettings: View {
    @UserSetting(\.enableNotifications) var enableNotifications
    @ObservedObject private var appNotifications = AppNotifications.shared

    var body: some View {
        Section("Notifications") {
            Toggle(isOn: $enableNotifications) {
                RowLabel(symbol: "bell", title: "Athan reminders", detail: "A notification at each salat")
            }
            .toggleStyle(.switch)
            .onChange(of: enableNotifications) {
                if enableNotifications {
                    appNotifications.requestAuth()
                }
            }
            if enableNotifications, let error = appNotifications.error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 11))
            }
        }
    }
}

private struct LocationSettings: View {
    @ObservedObject private var userSettings = UserSettings.shared
    @StateObject private var locationSearch = LocationSearch()
    @State private var query = ""

    var body: some View {
        Section {
            RowLabel(
                symbol: "mappin.and.ellipse",
                title: userSettings.address.isEmpty ? "No location yet" : userSettings.address,
                detail: userSettings.address.isEmpty ? "Search for your city below" : "Salat times are calculated for this place"
            )
        }
        Section("Change location") {
            TextField(text: $query, prompt: Text("City, e.g. Medina or Brooklyn, NY")) {
                Image(systemName: "magnifyingglass")
            }
            .onChange(of: query) {
                locationSearch.searchTerm = query
            }
            ForEach(locationSearch.locationResults) { place in
                Button {
                    userSettings.latitude = place.latitude
                    userSettings.longitude = place.longitude
                    userSettings.address = place.title
                } label: {
                    HStack {
                        RowLabel(symbol: "mappin", title: place.name, detail: place.detail)
                        Spacer()
                        if place.title == userSettings.address {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private extension Location {
    /// "Brooklyn" from "Brooklyn, Kings County, New York, United States".
    var name: String {
        title.components(separatedBy: ", ").first ?? title
    }

    /// "Kings County, New York, United States".
    var detail: String {
        title.components(separatedBy: ", ").dropFirst().joined(separator: ", ")
    }
}

private struct AboutSettings: View {
    var body: some View {
        Section {
            HStack(spacing: 14) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Salat Times Bar")
                        .font(.system(size: 15, weight: .semibold))
                    Text("The next salat, always in your menu bar.")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
        Section {
            LabeledContent {
                Text(appVersion)
            } label: {
                RowLabel(symbol: "info.circle", title: "Version")
            }
            LabeledContent {
                CheckForUpdatesView()
            } label: {
                RowLabel(symbol: "arrow.down.circle", title: "Updates")
            }
            LabeledContent {
                Text("Aladhan")
            } label: {
                RowLabel(symbol: "clock", title: "Salat times")
            }
            LabeledContent {
                Text("OpenStreetMap")
            } label: {
                RowLabel(symbol: "map", title: "Place search")
            }
        }
    }
}

#Preview {
    UserSettingsContentView()
        .frame(width: 700, height: 520)
}
