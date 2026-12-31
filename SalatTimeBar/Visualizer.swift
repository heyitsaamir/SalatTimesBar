//
//  Visualizer.swift
//  SalatTimeBar
//
//  Created by Aamir Jawaid on 1/4/24.
//

import SwiftUI

/// The popover's timeline: one track across the day from Fajr to Isha, filled in the accent
/// color up to now, a dot and symbol at each salat (accent once passed, larger for the
/// next one), a dot at now, and a countdown to the next salat under it.
struct Visualizer: View {
    /// Fajr through Isha of the day to draw.
    let day: [SalatTime]
    /// The next salat.
    let next: SalatTime?
    var now: Date = .now

    private static let inset = 8.0
    private static let labelY = 6.0
    private static let trackY = 18.0
    private static let countdownY = 35.0
    private static let trackHeight = 2.0

    var body: some View {
        GeometryReader { geometry in
            let left = Self.inset
            let right = geometry.size.width - Self.inset
            let nowX = x(for: now, left: left, right: right)
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.25))
                    .frame(width: right - left, height: Self.trackHeight)
                    .position(x: (left + right) / 2, y: Self.trackY)
                if nowX > left {
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: nowX - left, height: Self.trackHeight)
                        .position(x: (left + nowX) / 2, y: Self.trackY)
                }
                ForEach(day, id: \.time) { salat in
                    let isNext = salat.time == next?.time
                    let stopX = x(for: salat.time, left: left, right: right)
                    Circle()
                        .fill(salat.time < now ? Color.accentColor : Color.secondary.opacity(isNext ? 0.9 : 0.5))
                        .frame(width: 4, height: 4)
                        .position(x: stopX, y: Self.trackY)
                    Image(systemName: salat.type.icon)
                        .font(.system(size: 9, weight: isNext ? .bold : .regular))
                        .foregroundStyle(salat.time < now ? Color.accentColor : isNext ? Color.primary : Color.secondary)
                        .position(x: stopX, y: Self.labelY)
                }
                // Now, as a small slider knob.
                Circle()
                    .fill(Color.white)
                    .frame(width: 9, height: 9)
                    .shadow(color: .black.opacity(0.35), radius: 1, y: 0.5)
                    .position(x: nowX, y: Self.trackY)
                if let next {
                    let countdownWidth = 140.0
                    // Under the knob, except before Fajr, when it sits at the start and the
                    // countdown reads better centered.
                    let pinned = nowX <= left + 0.5 || nowX >= right - 0.5
                    let followX = min(max(nowX, countdownWidth / 2), geometry.size.width - countdownWidth / 2)
                    Text("\(next.type.longDescription) in \(SmartLabel.shortDuration(next.time.timeIntervalSince(now)))")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.secondary)
                        .frame(width: countdownWidth)
                        .position(x: pinned ? geometry.size.width / 2 : followX, y: Self.countdownY)
                }
            }
        }
        .frame(height: 42)
    }

    private func x(for time: Date, left: Double, right: Double) -> Double {
        guard let first = day.first?.time, let last = day.last?.time, last > first else {
            return left
        }
        let clamped = min(max(time, first), last)
        return left + clamped.timeIntervalSince(first) / last.timeIntervalSince(first) * (right - left)
    }
}

#Preview {
    let start = Calendar.current.startOfDay(for: .now)
    let day = [
        SalatTime(type: .Fajr, time: start.addingTimeInterval(5 * 3600 + 25 * 60)),
        SalatTime(type: .Sunrise, time: start.addingTimeInterval(6 * 3600 + 41 * 60)),
        SalatTime(type: .Dhuhr, time: start.addingTimeInterval(12 * 3600 + 33 * 60)),
        SalatTime(type: .Asr, time: start.addingTimeInterval(15 * 3600 + 54 * 60)),
        SalatTime(type: .Maghrib, time: start.addingTimeInterval(18 * 3600 + 25 * 60)),
        SalatTime(type: .Isha, time: start.addingTimeInterval(20 * 3600 + 25 * 60)),
    ]
    return Visualizer(day: day, next: day[3], now: start.addingTimeInterval(13 * 3600))
        .frame(width: 214)
        .padding()
}
