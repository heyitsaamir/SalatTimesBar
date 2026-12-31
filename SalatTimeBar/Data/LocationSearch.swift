//
//  LocationSearch.swift
//  SalatTimeBar
//
//  Created by Aamir Jawaid on 12/18/23.
//

import Foundation
import Combine

struct Location: Identifiable, Hashable {
    var id: Int {
        return hashValue
    }
    
    public let title: String
    public let subtitle: String
    public let latitude: String
    public let longitude: String
    
    init(title: String, description: String, latitude: String = "", longitude: String = "") {
        self.title = title
        self.subtitle = description
        self.latitude = latitude
        self.longitude = longitude
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(title)
        hasher.combine(subtitle)
    }
}

struct NominatimResponse: Codable {
    let displayName: String
    let lat: String
    let lon: String
    let type: String
    
    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case lat, lon, type
    }
}

class LocationSearch: ObservableObject {
    private var cancellables: Set<AnyCancellable> = []
    
    @Published var locationResults: [Location] = []
    @Published var searchTerm = ""
    
    init() {
        $searchTerm
            .debounce(for: .seconds(0.5), scheduler: RunLoop.main)
            .removeDuplicates()
            .filter { !$0.isEmpty }
            .flatMap { searchTerm in
                self.searchLocations(query: searchTerm)
            }
            .receive(on: DispatchQueue.main)
            .sink(
                receiveCompletion: { _ in },
                receiveValue: { [weak self] results in
                    self?.locationResults = results
                }
            )
            .store(in: &cancellables)
    }
    
    private func searchLocations(query: String) -> AnyPublisher<[Location], Never> {
        // `.urlQueryAllowed` leaves `&` and `=` alone, which would cut the query short.
        let unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
        let urlString = "https://nominatim.openstreetmap.org/search?q=\(encodedQuery)&format=json&limit=10"
        
        guard let url = URL(string: urlString) else {
            return Just([]).eraseToAnyPublisher()
        }
        
        var request = URLRequest(url: url)
        request.setValue("SalatTimesBar (macOS menu bar app)", forHTTPHeaderField: "User-Agent") // Required by Nominatim
        
        return URLSession.shared.dataTaskPublisher(for: request)
            .map(\.data)
            .decode(type: [NominatimResponse].self, decoder: JSONDecoder())
            .map { responses in
                responses.map { response in
                    Location(
                        title: response.displayName,
                        description: "\(response.type): \(response.lat), \(response.lon)",
                        latitude: response.lat,
                        longitude: response.lon
                    )
                }
            }
            .replaceError(with: [])
            .eraseToAnyPublisher()
    }
}
