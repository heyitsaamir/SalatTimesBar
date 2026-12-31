//
//  SalatTimeData.swift
//  SalatTimeBar
//
//  Created by Aamir Jawaid on 8/5/23.
//

import Foundation
import Alamofire
import BackgroundTasks
import UserNotifications

struct SalatTimeDate: Decodable {
    var readable: String
    var timestamp: String
    
    var date: Date? {
        if let timeIntervalSince1970 = Double(self.timestamp) {
            return Date(timeIntervalSince1970: timeIntervalSince1970)
        }
        
        return nil
    }
}

struct SalatTimeDay: Decodable {
    var timings: [String: String]
    var date: SalatTimeDate
}

struct SalatTimesJson: Decodable {
    var data:[SalatTimeDay]
}

struct SalatTimeErrorJson: Decodable {
    var code: Int
    var status: String
    var data: String?
}

let isoFormatter = ISO8601DateFormatter()

enum NetworkError: Error {
    // Throw when an invalid password is entered
    case InvalidDate(internalError: String? = nil)
    
    case InvalidData(internalError: String? = nil)
    
    case NotAsked(internalError: String? = nil)
    
    case AddressNotSet(internalError: String? = nil)
    
    var description: String {
        get {
            switch self {
            case .AddressNotSet:
                return "The location needs to be set in the settings"
            case .InvalidData(let internalError):
                return "There was some trouble getting information from the service. Please try again in a bit \(internalError != nil ? " - \(internalError!)" : "")"
            case .InvalidDate:
                return "Something went wrong with the date"
            case .NotAsked:
                return "The salat times are being retrieved"
            }
        }
    }
}

/// Where to get times for: by coordinates when a place was picked from a search, else by
/// address, which Aladhan geocodes itself.
struct SalatPlace: Hashable {
    let address: String
    let latitude: String
    let longitude: String

    var hasCoordinates: Bool { !latitude.isEmpty && !longitude.isEmpty }

    var cacheKey: String { "\(address)|\(latitude),\(longitude)" }

    init(address: String, latitude: String, longitude: String) {
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
    }

    init(_ settings: UserSettings) {
        self.init(address: settings.address, latitude: settings.latitude, longitude: settings.longitude)
    }

    /// The `/{year}/{month}` path forms; the query-string forms now redirect to them.
    func calendarRequest(year: Int, month: Int, school: SalatSchool) -> (url: String, parameters: [String: String]) {
        var parameters = ["iso8601": "true", "school": String(school.rawValue)]
        if hasCoordinates {
            parameters["latitude"] = latitude
            parameters["longitude"] = longitude
            return ("https://api.aladhan.com/v1/calendar/\(year)/\(month)", parameters)
        }
        parameters["address"] = address
        return ("https://api.aladhan.com/v1/calendarByAddress/\(year)/\(month)", parameters)
    }
}

struct CurrentParameter: Hashable {
    let place: SalatPlace
    let salatSchool: SalatSchool
}

typealias StoredSalatTimes = (startOfMonthDate: Date, times: [SalatTime])

class AthanTimings: ObservableObject {
    static let shared = AthanTimings()
    
    private let userSettings: UserSettings
    private let notifications: AppNotifications
    private let fetcher: AthanNetworkFetcher
    private var midnightTimer: Timer?
    private var uiTimer: Timer?
    private let dispatchQueue = DispatchQueue(label: "Salat Time Serial Queue")
    private var currentParameter: CurrentParameter?
    @Published var currentSalatTimes = Result<CurrentSalatTimes, NetworkError>.failure(.NotAsked(internalError: nil))
    
    init(userSettings: UserSettings = .shared, notifications: AppNotifications = .shared) {
        fetcher = AthanNetworkFetcher()
        self.userSettings = userSettings
        self.notifications = notifications
        
    }
    
    func refresh() {
        setupTimers()
    }
    
    deinit {
        print("Invalidating timer");
        midnightTimer?.invalidate()
    }
    
    private func fetch() async -> Void {
        print("[\(Date.now.ISO8601Format())] fetching salat times")
        let currentMonth = Date.now.startOfMonth
        let nextMonth = currentMonth.computeDate(byAdding: .month, value: 1).startOfMonth
        print("[\(Date.now.ISO8601Format())] fetching for \(currentMonth.description) \(nextMonth.description)")
        do {
            let place = SalatPlace(self.userSettings)
            let dataForCurrentDate = try await self.fetcher.fetchAthanTimesIfNecessary(for: currentMonth, place: place, salatSchool: self.userSettings.salatSchool)
            let dataForNextMonthDate = try await self.fetcher.fetchAthanTimesIfNecessary(for: nextMonth, place: place, salatSchool: self.userSettings.salatSchool)
            DispatchQueue.main.async {
                var salatTimes: [SalatTime] = []
                var hasErrored = false
                [dataForCurrentDate, dataForNextMonthDate].forEach { data in
                    switch data {
                    case .success(let json):
                        salatTimes += json.times
                        self.currentParameter = CurrentParameter(place: place, salatSchool: self.userSettings.salatSchool)
                    case .failure(let error):
                        self.currentSalatTimes = .failure(error)
                        hasErrored = true
                    }
                }
                
                if !hasErrored {
                    let currentSalatTimes = CurrentSalatTimes(salatTimes: salatTimes)
                    self.currentSalatTimes = .success(currentSalatTimes)
                    self.computeCurrentSalatIndex()
                    self.scheduleNotifications()
                }
            }
        } catch let error {
            print(error.localizedDescription)
        }
    }
    
    private func setupTimers() {
        // Setup midnight timer for next refresh
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: Date().addingTimeInterval(86400))
        midnightTimer?.invalidate() // A settings change calls this again; don't stack timers.
        midnightTimer = Timer(fire: midnight,
                             interval: 86400,
                             repeats: true) { [weak self] midnightTimer in
            guard let self = self, midnightTimer.isValid else {
                return
            }
            
            Task {
                await self.fetch()
            }
        }
        RunLoop.main.add(midnightTimer!, forMode: .common)
        midnightTimer?.fire()
        let now = Date()
        let nextMinute = calendar.date(bySetting: .second, value: 1, of: now)?.addingTimeInterval(60) ?? now
        
        uiTimer?.invalidate() // Clean up existing timer if any
        uiTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.computeCurrentSalatIndex()
        }
        
        // Delay the timer start to align with minute boundary
        uiTimer?.fireDate = nextMinute
        RunLoop.main.add(uiTimer!, forMode: .common)
    }
    
    
    
    private var shouldRun: Bool {
        if let currentParameter = self.currentParameter, (currentParameter.place != SalatPlace(self.userSettings) || currentParameter.salatSchool != self.userSettings.salatSchool) {
            return true
        }
        switch (self.currentSalatTimes) {
        case .success(let salatTimes):
            let currentSalatTime = salatTimes.currentSalatTime
            if let currentSalatTime = currentSalatTime {
                return currentSalatTime.time < Date.now
            } else {
                return true
            }
        case .failure:
            return true
        }
    }
    
    private func computeCurrentSalatIndex() {
        switch (self.currentSalatTimes) {
        case .success(let salatTimes):
            var currentSalatTime = salatTimes
            currentSalatTime.computeCurrentSalatIndex()
            self.currentSalatTimes = .success(currentSalatTime)
        case .failure(let error):
            print("No exisiting salat time because of \(error.localizedDescription)")
        }
    }
    
    private func scheduleNotifications() {
        guard self.userSettings.enableNotifications else {
            print("Notifications are disabled")
            return
        }
        
        switch (self.currentSalatTimes) {
        case .success(let salatTimes):
            notifications.scheduleNotifications(for: salatTimes.salatTimes)
        case .failure:
            break
        }
    }
}

class AthanNetworkFetcher {
    private var cache: Dictionary<String, [SalatTime]>
    private let userSettings: UserSettings
    private let errorDecoder = JSONDecoder()
    
    init(userSettings: UserSettings = .shared) {
        self.cache = Dictionary()
        self.userSettings = userSettings
    }
    
    func fetchAthanTimesIfNecessary(for date: Date, place: SalatPlace, salatSchool: SalatSchool) async throws -> Result<StoredSalatTimes, NetworkError> {
        let components = date.get(.year, .month)
        guard let year = components.year, let month = components.month else {
            return .failure(.InvalidDate(internalError: "Invalid year \(components.year ?? -1) or month \(components.month ?? -1)"))
        }
        
        guard userSettings.address != "" else {
            return .failure(.AddressNotSet(internalError: nil))
        }
        
        let cacheKey = "\(year)|\(month)|\(place.cacheKey)|\(salatSchool.rawValue)"
        
        if let existingResult = self.cache[cacheKey] {
            return .success((startOfMonthDate: date.startOfMonth, times: existingResult))
        }
        
        let request = place.calendarRequest(year: year, month: month, school: salatSchool)
        let networkResult = try await self.fetchAthanTime(url: request.url, parameters: request.parameters)
        
        switch networkResult {
        case .success(let json):
            let results = json.data.flatMap { salatTimeDay in
                return salatTimeDay.timings.compactMap { (key, value) -> SalatTime? in
                    if let salatType = SalatType(rawValue: key), let salatTime = isoFormatter.date(from: value) {
                        return SalatTime(type: salatType, time: salatTime)
                    }
                    
                    return nil
                }
            }.sorted { a, b in
                a.time.compare(b.time) == .orderedAscending
            }
            
            self.cache[cacheKey] = results
            return .success((startOfMonthDate: date.startOfMonth, times: results))
        case .failure(let error):
            return .failure(error)
        }
    }
    
    private func fetchAthanTime(url: String, parameters: [String: String]) async throws -> Result<SalatTimesJson, NetworkError> {
        return try await withCheckedThrowingContinuation { continuation in
            //            continuation.resume(returning: .success(generatePrayerTimingsForMonth(currentTime: Date.now) as! SalatTimesJson))
            AF.request(url, method: .get, parameters: parameters)
                .validate(statusCode: 200..<300)
                .responseDecodable(of:SalatTimesJson.self) { response in
                switch response.result {
                case .success(let salatTime):
                    continuation.resume(returning: .success(salatTime))
                case .failure(let error):
                    var internalError: String? = nil
                    if let data = response.data {
                        do {
                            let json = try self.errorDecoder.decode(SalatTimeErrorJson.self, from: data)
                            internalError = json.data != nil ? json.data! : nil
                        } catch {
                            print(error)
                        }
                    }
                    
                    continuation.resume(returning: .failure(NetworkError.InvalidData(internalError: internalError ?? error.localizedDescription)))
                }
            }
        }
    }
}

