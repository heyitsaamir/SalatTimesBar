//
//  Visualizer.swift
//  SalatTimeBar
//
//  Created by Aamir Jawaid on 1/4/24.
//

import SwiftUI

/// The popover's timeline: one track across the day from Fajr to Isha, filled in the accent
/// color up to now, a dot and short name at each salat (accent once passed, larger for the
/// next one), a dot at now, and a countdown to the next salat under it.
struct Visualizer: View {
    /// Fajr through Isha of the day to draw.
    let day: [SalatTime]
    /// The next salat, which may be tomorrow's Fajr.
    let next: SalatTime?
    var now: Date = .now

    private static let inset = 8.0
    private static let labelY = 6.0
    private static let trackY = 18.0
    private static let countdownY = 36.0
    private static let trackHeight = 3.0

    var body: some View {
        GeometryReader { geometry in
            let left = Self.inset
            let right = geometry.size.width - Self.inset
            let nowX = x(for: now, left: left, right: right)
            ZStack(alignment: .topLeading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.3))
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
                    let color = tone(for: salat, isNext: isNext)
                    if isNext {
                        // A ring, so it can't be mistaken for the "now" dot.
                        Circle()
                            .fill(Color.background)
                            .overlay(Circle().stroke(color, lineWidth: 1.5))
                            .frame(width: 8, height: 8)
                            .position(x: stopX, y: Self.trackY)
                    } else {
                        Circle()
                            .fill(color)
                            .frame(width: 5, height: 5)
                            .position(x: stopX, y: Self.trackY)
                    }
                    Text(salat.type.shortDescription)
                        .font(.system(size: 8, weight: isNext ? .bold : .regular))
                        .foregroundStyle(color)
                        .position(x: stopX, y: Self.labelY)
                }
                Circle()
                    .fill(Color.primary.opacity(0.18))
                    .frame(width: 12, height: 12)
                    .position(x: nowX, y: Self.trackY)
                Circle()
                    .fill(Color.primary)
                    .frame(width: 7, height: 7)
                    .position(x: nowX, y: Self.trackY)
                if let next {
                    let countdownWidth = 140.0
                    // Under the now dot, except before Fajr and after Isha, when the dot sits at an
                    // end and the countdown reads better centered.
                    let pinned = nowX <= left + 0.5 || nowX >= right - 0.5
                    let followX = min(max(nowX, countdownWidth / 2), geometry.size.width - countdownWidth / 2)
                    let centerX = pinned ? geometry.size.width / 2 : followX
                    Text("\(next.type.longDescription) in \(SmartLabel.shortDuration(next.time.timeIntervalSince(now)))")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.primary)
                        .frame(width: countdownWidth)
                        .position(x: centerX, y: Self.countdownY)
                }
            }
        }
        .frame(height: 44)
    }

    private func x(for time: Date, left: Double, right: Double) -> Double {
        guard let first = day.first?.time, let last = day.last?.time, last > first else {
            return left
        }
        let clamped = min(max(time, first), last)
        return left + clamped.timeIntervalSince(first) / last.timeIntervalSince(first) * (right - left)
    }

    private func tone(for salat: SalatTime, isNext: Bool) -> Color {
        if salat.time < now {
            return .accentColor
        }
        return isNext ? .primary : .secondary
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
