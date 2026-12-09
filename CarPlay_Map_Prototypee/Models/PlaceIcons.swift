//
//  PlaceIcons.swift
//  CarPlay_Map_Prototypee
//
//  The emoji each place gets on the map. Apple's data only says "restaurant", never "burger",
//  so the specific dish comes from the place's name; then a festive swap for the theme;
//  then one emoji per Apple place type; then 📍.
//

import MapKit

enum PlaceIcons {
    struct Kind {
        let emoji: String
        let label: String
    }

    /// Place types fetched for the map, with their default emoji and spoken label.
    static let kinds: [MKPointOfInterestCategory: Kind] = [
        .restaurant: Kind(emoji: "🍽️", label: "Restaurant"),
        .cafe: Kind(emoji: "☕️", label: "Cafe"),
        .bakery: Kind(emoji: "🥐", label: "Bakery"),
        .brewery: Kind(emoji: "🍺", label: "Brewery"),
        .winery: Kind(emoji: "🍷", label: "Winery"),
        .distillery: Kind(emoji: "🥃", label: "Distillery"),
        .nightlife: Kind(emoji: "🍸", label: "Nightlife"),
        .foodMarket: Kind(emoji: "🛒", label: "Grocery"),
        .store: Kind(emoji: "🛍️", label: "Store"),
        .gasStation: Kind(emoji: "⛽️", label: "Gas station"),
        .evCharger: Kind(emoji: "🔋", label: "EV charger"),
        .parking: Kind(emoji: "🅿️", label: "Parking"),
        .carRental: Kind(emoji: "🚗", label: "Car rental"),
        .automotiveRepair: Kind(emoji: "🔧", label: "Car repair"),
        .publicTransport: Kind(emoji: "🚉", label: "Transit"),
        .airport: Kind(emoji: "✈️", label: "Airport"),
        .hotel: Kind(emoji: "🏨", label: "Hotel"),
        .pharmacy: Kind(emoji: "💊", label: "Pharmacy"),
        .hospital: Kind(emoji: "🏥", label: "Hospital"),
        .atm: Kind(emoji: "🏧", label: "ATM"),
        .bank: Kind(emoji: "🏦", label: "Bank"),
        .postOffice: Kind(emoji: "📮", label: "Post office"),
        .police: Kind(emoji: "🚓", label: "Police"),
        .fireStation: Kind(emoji: "🚒", label: "Fire station"),
        .laundry: Kind(emoji: "🧺", label: "Laundry"),
        .beauty: Kind(emoji: "💇", label: "Salon"),
        .spa: Kind(emoji: "💆", label: "Spa"),
        .fitnessCenter: Kind(emoji: "🏋️", label: "Gym"),
        .school: Kind(emoji: "🏫", label: "School"),
        .university: Kind(emoji: "🎓", label: "University"),
        .library: Kind(emoji: "📚", label: "Library"),
        .museum: Kind(emoji: "🏛️", label: "Museum"),
        .theater: Kind(emoji: "🎭", label: "Theater"),
        .movieTheater: Kind(emoji: "🎬", label: "Cinema"),
        .musicVenue: Kind(emoji: "🎵", label: "Music venue"),
        .stadium: Kind(emoji: "🏟️", label: "Stadium"),
        .park: Kind(emoji: "🌳", label: "Park"),
        .nationalPark: Kind(emoji: "🏞️", label: "National park"),
        .beach: Kind(emoji: "🏖️", label: "Beach"),
        .zoo: Kind(emoji: "🦁", label: "Zoo"),
        .aquarium: Kind(emoji: "🐠", label: "Aquarium"),
        .amusementPark: Kind(emoji: "🎢", label: "Amusement park"),
        .landmark: Kind(emoji: "📸", label: "Landmark"),
        .castle: Kind(emoji: "🏰", label: "Castle"),
        .bowling: Kind(emoji: "🎳", label: "Bowling"),
        .golf: Kind(emoji: "⛳️", label: "Golf"),
        .swimming: Kind(emoji: "🏊", label: "Swimming"),
        .animalService: Kind(emoji: "🐾", label: "Pet care"),
    ]

    /// Specific first: the earliest match wins. Words match whole ("bar" won't match "Barber").
    // shortcut: guesses the dish from English names and a few known chains; MapKit has no
    // cuisine data. Replace with a real data source (e.g. Foursquare categories) if needed.
    private static let byName: [(words: [String], emoji: String)] = [
        (["burger", "burgers", "mcdonald", "mcdonalds", "wendy", "wendys", "five guys", "shake shack", "burger king", "burger singh"], "🍔"),
        (["pizza", "pizzeria", "dominos", "domino", "papa john"], "🍕"),
        (["kfc", "chicken", "wings", "popeyes", "nandos"], "🍗"),
        (["taco", "tacos", "taqueria", "burrito", "chipotle", "mexican"], "🌮"),
        (["sushi"], "🍣"),
        (["ramen", "noodle", "noodles", "pho"], "🍜"),
        (["momo", "momos", "dumpling", "dumplings", "dim sum"], "🥟"),
        (["biryani", "curry", "dhaba", "thali", "haldiram", "haldirams", "indian", "punjabi"], "🍛"),
        (["dosa", "idli", "udupi"], "🫓"),
        (["chinese", "wok", "szechuan"], "🥡"),
        (["pasta", "italian", "trattoria"], "🍝"),
        (["subway", "sandwich", "sandwiches", "deli", "sub"], "🥪"),
        (["donut", "donuts", "doughnut", "dunkin"], "🍩"),
        (["ice cream", "gelato", "baskin", "creamery", "naturals", "kulfi"], "🍦"),
        (["cake", "cakes", "patisserie", "pastry", "dessert", "desserts", "sweets", "mithai"], "🍰"),
        (["bubble tea", "boba"], "🧋"),
        (["chai", "chaayos", "tea"], "🫖"),
        (["juice", "smoothie", "smoothies"], "🧃"),
        (["salad", "vegan", "healthy"], "🥗"),
        (["coffee", "cafe", "café", "espresso", "starbucks", "costa", "barista", "blue tokai", "roastery"], "☕️"),
        (["pancake", "pancakes", "waffle", "waffles", "breakfast"], "🥞"),
        (["wine"], "🍷"),
        (["bar", "pub", "brewery", "beer", "taproom", "brewpub"], "🍺"),
        (["gym", "fitness", "crossfit", "yoga"], "🏋️"),
    ]

    /// Theme swaps by place type, used when the name gives nothing more specific.
    private static func festive(_ theme: MapTheme, _ category: MKPointOfInterestCategory) -> String? {
        switch (theme, category) {
        case (.christmas, .park), (.christmas, .nationalPark): "🎄"
        case (.christmas, .store), (.christmas, .foodMarket): "🎁"
        case (.christmas, .cafe): "🍪"
        case (.halloween, .park), (.halloween, .nationalPark): "🎃"
        case (.halloween, .hotel): "🏚️"
        case (.halloween, .foodMarket), (.halloween, .store): "🍬"
        case (.diwali, .park), (.diwali, .nationalPark): "🎆"
        case (.diwali, .foodMarket), (.diwali, .store): "🪔"
        case (.diwali, .bakery): "🍬"
        default: nil
        }
    }

    static func emoji(for item: MKMapItem, theme: MapTheme) -> String {
        emoji(name: item.name ?? "", category: item.pointOfInterestCategory, theme: theme)
    }

    static func emoji(name: String, category: MKPointOfInterestCategory?, theme: MapTheme) -> String {
        // Words only, space-padded, so " bar " matches the whole word ("Domino's" -> " domino s ").
        let words = " " + name.lowercased().split { !$0.isLetter }.joined(separator: " ") + " "
        if let match = byName.first(where: { $0.words.contains { words.contains(" \($0) ") } }) {
            return match.emoji
        }
        guard let category else { return "📍" }
        return festive(theme, category) ?? kinds[category]?.emoji ?? "📍"
    }

    static func label(for item: MKMapItem) -> String {
        item.pointOfInterestCategory.flatMap { kinds[$0]?.label } ?? "Place"
    }

    #if DEBUG
    static func selfCheck() {
        assert(emoji(name: "Burger Singh", category: .restaurant, theme: .classic) == "🍔")
        assert(emoji(name: "Domino's Pizza", category: .restaurant, theme: .classic) == "🍕")
        assert(emoji(name: "McDonald's", category: .restaurant, theme: .classic) == "🍔")
        assert(emoji(name: "Chai Sutta Bar", category: .cafe, theme: .classic) == "🫖", "chai beats bar")
        assert(emoji(name: "Royal Barber Shop", category: .beauty, theme: .classic) == "💇", "barber is not a bar")
        assert(emoji(name: "Haldiram's", category: .restaurant, theme: .classic) == "🍛")
        assert(emoji(name: "City Park", category: .park, theme: .christmas) == "🎄")
        assert(emoji(name: "City Park", category: .park, theme: .classic) == "🌳")
        assert(emoji(name: "Starbucks", category: .cafe, theme: .christmas) == "☕️", "name beats festive")
        assert(emoji(name: "Unknown", category: nil, theme: .classic) == "📍")
    }
    #endif
}
