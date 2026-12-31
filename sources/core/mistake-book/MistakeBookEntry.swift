import Foundation

/// A visible row in the mistake book. Statistics belong to the original term, not its row position.
struct MistakeBookEntry: Identifiable, Equatable {
    let text: String
    var added: Date
    let correct: Int
    let errors: Int
    let lastPractice: Date?

    var id: String { text }
    var attempts: Int { correct + errors }
    var accuracy: Double? { attempts == 0 ? nil : Double(correct) / Double(attempts) }
}
