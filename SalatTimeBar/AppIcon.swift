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

struct AppIcon: View {
    @EnvironmentObject var vm: AthanTimings
    @UserSetting(\.visibleTime) var visibleTime
    @UserSetting(\.format) var format
    
    var body: some View {
        switch self.vm.currentSalatTimes {
        case .success(let currentSalatTimes):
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
