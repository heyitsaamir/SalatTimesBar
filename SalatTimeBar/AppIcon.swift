//
//  AppIcon.swift
//  SalatTimeBar
//
//  Created by Aamir Jawaid on 8/4/23.
//

import SwiftUI

fileprivate struct AppIconForSalatTime: View {
    let salatTime: SalatTime
    @UserSetting(\.format) var format
    
    var body: some View {
        HStack {
            Image(systemName: salatTime.type.icon)
                .imageScale(.large)
                .foregroundStyle(.tint)
            Text(salatTime.fullDisplay(format: format))
        }
    }
}

/// The Smart label. Menu bar labels are drawn as monochrome templates, so the accent-colored
/// version is rendered to a non-template image.
fileprivate struct SmartAppIcon: View {
    let label: SmartLabel

    var body: some View {
        if label.emphasis, let image = Self.accentImage(for: label) {
            Image(nsImage: image)
        } else {
            HStack {
                Image(systemName: label.salat.type.icon)
                    .imageScale(.large)
                Text(label.text)
            }
        }
    }

    @MainActor
    private static func accentImage(for label: SmartLabel) -> NSImage? {
        let font = Font(NSFont.menuBarFont(ofSize: 0))
        let content = HStack(spacing: 5) {
            Image(systemName: label.salat.type.icon)
                .imageScale(.large)
            Text(label.text)
        }
        .font(font)
        .foregroundStyle(Color(nsColor: .controlAccentColor))
        let renderer = ImageRenderer(content: content)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        guard let image = renderer.nsImage else {
            return nil
        }
        image.isTemplate = false
        return image
    }
}

#if DEBUG
/// Debug builds only: launched with `-SmartDemo YES`, the label cycles through every Smart
/// state for the next salat, three seconds each, so they can be seen without waiting.
fileprivate struct SmartDemoIcon: View {
    let times: [SalatTime]

    /// Relative to the athan: over an hour before, within the hour, the last 15 minutes,
    /// at the athan, still "now", and moved on to the next salat.
    private static let offsets: [TimeInterval] = [-2 * 3600, -54 * 60, -9 * 60, 1, 15 * 60, 21 * 60]

    // A plain timer: a `TimelineView` in a menu bar label makes it redraw in a tight loop.
    @State private var tick = Date.now
    private let timer = Timer.publish(every: 3, on: .main, in: .common).autoconnect()

    var body: some View {
        Group {
            if let label = Self.label(times: times, tick: tick) {
                SmartAppIcon(label: label)
            }
        }
        .onReceive(timer) { tick = $0 }
    }

    private static func label(times: [SalatTime], tick: Date) -> SmartLabel? {
        guard let target = times.first(where: { $0.time > .now && $0.type != .Sunrise }) else {
            return nil
        }
        let step = Int(tick.timeIntervalSince1970 / 3) % offsets.count
        return SmartLabel(times: times, now: target.time.addingTimeInterval(offsets[step]))
    }
}
#endif

struct AppIcon: View {
    @EnvironmentObject var vm: AthanTimings
    @UserSetting(\.visibleTime) var visibleTime
    @UserSetting(\.format) var format
    
    var body: some View {
        switch self.vm.currentSalatTimes {
        case .success(let currentSalatTimes):
            #if DEBUG
            if format == .Smart && UserDefaults.standard.bool(forKey: "SmartDemo") {
                return AnyView(SmartDemoIcon(times: currentSalatTimes.salatTimes))
            }
            #endif
            if format == .Smart, let label = SmartLabel(times: currentSalatTimes.salatTimes) {
                return AnyView(SmartAppIcon(label: label))
            } else if let currentSalatTimeIndex = currentSalatTimes.currentSalatIndex {
                var salatTime = currentSalatTimes.salatTimes[ visibleTime == .Previous && currentSalatTimeIndex - 1 >= 0 ? currentSalatTimeIndex - 1 : currentSalatTimeIndex]
                if (visibleTime == .Previous && salatTime.type == .Sunrise && currentSalatTimeIndex - 2 >= 0) {
                    salatTime = currentSalatTimes.salatTimes[currentSalatTimeIndex - 2]
                }
                return AnyView(AppIconForSalatTime(salatTime: salatTime))
            } else {
                return AnyView(Text("Foo"))
            }
        case .failure(let error):
            switch error {
            case .AddressNotSet:
                return AnyView(Image(systemName: "moon.zzz.fill"))
            case .InvalidData:
                return AnyView(Image(systemName: "exclamationmark.triangle.fill"))
            case .NotAsked:
                return AnyView(Image(systemName: "moon.dust"))
            case .InvalidDate:
                return AnyView(Text("Unknown"))
            }
        }
    }
}
