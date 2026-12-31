//
//  SalatTime.swift
//  SalatTimeBar
//
//  Created by Aamir Jawaid on 8/5/23.
//

import Foundation

enum SalatType: String, Decodable {
    case Fajr,
         Sunrise,
         Dhuhr,
         Asr,
         Maghrib,
         Isha
    
    var longDescription: String {
        return self.rawValue
    }
    
    var shortDescription: String {
        switch (self) {
        case .Fajr:
            return "F"
        case .Dhuhr:
            return "D"
        case .Asr:
            return "A"
        case .Maghrib:
            return "M"
        case .Isha:
            return "I"
        case .Sunrise:
            return "SR"
        }
    }
    
    var icon: String {
        switch (self) {
        case .Fajr:
            return "sun.horizon.fill"
        case .Dhuhr:
            return "sun.max"
        case .Asr:
            return "sun.haze"
        case .Maghrib:
            return "sun.horizon"
        case .Isha:
            return "moon.fill"
        case .Sunrise:
            return "sunrise.fill"
        }
    }
    
    var arabicDescription: String {
        switch (self) {
        case .Fajr:
            return "فَجْر"
        case .Dhuhr:
            return "ظُهْر"
        case .Asr:
            return "عَصْر"
        case .Maghrib:
            return "مَغْرِب‎"
        case .Isha:
            return "عِشَاء"
        case .Sunrise:
            return "شروق"
        }
    }
}

struct SalatTime: Hashable {
    var type: SalatType
    var time: Date
    
    func fullDisplay(format: Format) -> String {
        let type = self.typeDisplayText(format: format)
        let delimiter = type != "" ? " - " : ""
        return "\(type)\(delimiter)\(self.timeDisplayText)"
    }
    
    func typeDisplayText(format: Format) -> String {
        switch (format) {
        case .Short:
            return self.type.shortDescription
        case .Long, .Smart:
            return self.type.longDescription
        case .IconOnly:
            return ""
        }
    }
    
    var timeDisplayText: String {
        return self.time.formatted(date: .omitted, time: .shortened)
    }
}

struct CurrentSalatTimes {
    var salatTimes: [SalatTime]
    var currentSalatIndex: Int?
    
    var currentSalatTime: SalatTime? {
        guard let currentSalatIndex = self.currentSalatIndex else {
            return nil
        }
        
        return self.salatTimes[currentSalatIndex]
    }
    
    var nextSalatTime: SalatTime? {
        guard let currentSalatIndex = self.currentSalatIndex, currentSalatIndex + 1 <=  self.salatTimes.count - 1 else {
            return nil
        }
        
        return self.salatTimes[currentSalatIndex + 1]
    }
    
    var recentlyPassedSalatTime: SalatTime? {
        guard let currentSalatIndex = self.currentSalatIndex, currentSalatIndex - 1 >= 0 else {
            return nil
        }
        
        return self.salatTimes[currentSalatIndex - 1]
    }
    
    var salatsForToday: [SalatTime]? {
        guard let currentSalatIndex = self.currentSalatIndex else {
            return nil
        }
        
        // Find fajr
        var fajrIndex = currentSalatIndex - 1
        while (fajrIndex >= 0 && salatTimes[fajrIndex].type != .Fajr) {
            fajrIndex -= 1
        }
        
        // Return nil if no Fajr prayer is found
        if fajrIndex < 0 {
            if salatTimes[currentSalatIndex].type == .Fajr {
                fajrIndex = currentSalatIndex
            } else {
                return nil
            }
        }
        
        let lastIndex = min(salatTimes.count - 1, fajrIndex + 5)    // Fajr + Sunrise + 4 other prayers
        return Array(salatTimes[fajrIndex...lastIndex])
    }
    
    /// The day the timeline draws: the one the next salat belongs to, so after Isha it shows
    /// tomorrow, empty, with now at its start.
    func timelineDay(now: Date = .now) -> [SalatTime]? {
        guard let next = salatTimes.firstIndex(where: { $0.time > now }) else {
            return nil
        }
        var start = next
        while start > 0 && salatTimes[start].type != .Fajr {
            start -= 1
        }
        guard salatTimes[start].type == .Fajr, start + 6 <= salatTimes.count else {
            return nil
        }
        return Array(salatTimes[start..<start + 6])
    }

    /// The first salat still to come; at its exact time it counts as begun.
    func upcomingSalat(now: Date = .now) -> SalatTime? {
        return salatTimes.first { $0.time > now }
    }

    mutating func computeCurrentSalatIndex() {
        let currentDate = Date()
        self.currentSalatIndex = self.salatTimes.firstIndex { salatTime in
            salatTime.time >= currentDate
        }
    }
}


/// The Smart menu bar label: "Asr 3:54" (no AM/PM; the salat says which half of the day),
/// "Asr in 23m" within the hour, and "Asr now" for a while after the athan.
struct SmartLabel: Equatable {
    /// How long after an athan the label says "now".
    static let nowWindow: TimeInterval = 20 * 60
    /// How close a salat must be for a countdown.
    static let countdownWindow: TimeInterval = 60 * 60
    /// How close a salat must be for the accent color.
    static let closeWindow: TimeInterval = 15 * 60

    let salat: SalatTime
    let text: String
    /// Draw in the accent color: the salat is close or has just begun.
    let emphasis: Bool

    init?(times: [SalatTime], now: Date = .now) {
        // A salat whose time has come counts as begun, so it reads "now", never "in 0m".
        guard let index = times.firstIndex(where: { $0.time > now }) else {
            return nil
        }
        // Sunrise ends Fajr rather than starting a salat, so it never reads "now".
        if index > 0 {
            let previous = times[index - 1]
            if previous.type != .Sunrise && now.timeIntervalSince(previous.time) < Self.nowWindow {
                self.init(salat: previous, text: "\(previous.type.longDescription) now", emphasis: true)
                return
            }
        }
        let next = times[index]
        let left = next.time.timeIntervalSince(now)
        if left <= Self.countdownWindow {
            self.init(salat: next, text: "\(next.type.longDescription) in \(Self.shortDuration(left))", emphasis: left <= Self.closeWindow)
        } else {
            let clock = Self.clockWithoutPeriod(next.time)
            self.init(salat: next, text: "\(next.type.longDescription) \(clock)", emphasis: false)
        }
    }

    init(salat: SalatTime, text: String, emphasis: Bool) {
        self.salat = salat
        self.text = text
        self.emphasis = emphasis
    }

    /// "3:54" on a 12-hour clock (no AM/PM), "15:54" on a 24-hour clock.
    static func clockWithoutPeriod(_ date: Date, locale: Locale = .current, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        let minute = String(format: "%02d", parts.minute ?? 0)
        let pattern = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: locale) ?? ""
        if pattern.contains("a") {
            return "\(hour % 12 == 0 ? 12 : hour % 12):\(minute)"
        }
        return String(format: "%02d", hour) + ":" + minute
    }

    /// "2h 54m", "2h", or "54m", rounded up so it never reads "0m" before the time.
    static func shortDuration(_ seconds: TimeInterval) -> String {
        let totalMinutes = Int((max(seconds, 0) + 59) / 60)
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours == 0 {
            return "\(minutes)m"
        }
        return minutes == 0 ? "\(hours)h" : "\(hours)h \(minutes)m"
    }
}
