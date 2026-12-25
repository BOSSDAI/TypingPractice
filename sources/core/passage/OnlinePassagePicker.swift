import Foundation
import Observation

/// When you reopen the window, the app uses the saved filters and loads a new preview.
@MainActor
@Observable
final class OnlinePassagePicker {
    enum PreviewState {
        case loading
        case ready
        case noMatchingPassage
        case noMorePassages
        case loadFailed
    }

    let availableCategories: Set<PassageCategory>
    private(set) var selectedCategories: Set<PassageCategory>
    private(set) var selectedCharacterLimit: Int
    private(set) var previewPassage: Passage?
    private(set) var previewState = PreviewState.loading
    private(set) var previewRequestID = 0

    private let userDefaults: UserDefaults
    private let wikisourceClient: any WikisourceClient
    private let reviewedWorks: [WikisourceWork]
    private let currentPassageText: String
    private var previewedPassageTexts: Set<String> = []

    private static let selectedCharacterLimitKey = "randomPassage.upperBound"
    private static let selectedCategoriesKey = "randomPassage.categories"

    /// Opens the picker with saved filters and the Wikisource works we have checked.
    ///
    /// - Parameter currentPassageText: The current practice text to skip when choosing a preview.
    convenience init(currentPassageText: String) {
        self.init(
            currentPassageText: currentPassageText, userDefaults: .standard,
            wikisourceClient: WikisourceAPIClient(), reviewedWorks: WikisourceWork.reviewedWorks)
    }

    /// Restores saved filters and enables categories that have at least one reviewed work.
    ///
    /// - Parameter currentPassageText: The current practice text to skip when choosing a preview.
    /// - Parameter userDefaults: Where the app saves the selected length and categories.
    /// - Parameter wikisourceClient: The client that fetches pages from Wikisource.
    /// - Parameter reviewedWorks: The works the picker can choose from.
    init(
        currentPassageText: String, userDefaults: UserDefaults,
        wikisourceClient: any WikisourceClient, reviewedWorks: [WikisourceWork]
    ) {
        self.currentPassageText = currentPassageText
        self.userDefaults = userDefaults
        self.wikisourceClient = wikisourceClient
        self.reviewedWorks = reviewedWorks

        let availableCategories = Set(reviewedWorks.map(\.category))
        self.availableCategories = availableCategories
        let savedCategoryNames = userDefaults.stringArray(forKey: Self.selectedCategoriesKey) ?? []
        let restoredCategories = availableCategories.intersection(
            savedCategoryNames.compactMap(PassageCategory.init(rawValue:)))
        selectedCategories = restoredCategories.isEmpty ? availableCategories : restoredCategories

        let savedCharacterLimit = userDefaults.integer(forKey: Self.selectedCharacterLimitKey)
        selectedCharacterLimit = PassageLengthSelection.upperBounds.contains(savedCharacterLimit)
            ? savedCharacterLimit : PassageLengthSelection.defaultUpperBound
    }

    /// Changes the length only if the slider supports the new value.
    ///
    /// - Parameter characterLimit: The maximum number of characters for this slider value.
    func selectLength(_ characterLimit: Int) {
        guard characterLimit != selectedCharacterLimit,
            PassageLengthSelection.upperBounds.contains(characterLimit)
        else {
            return
        }
        selectedCharacterLimit = characterLimit
        userDefaults.set(characterLimit, forKey: Self.selectedCharacterLimitKey)
        resetPreview()
    }

    /// Updates the checked categories. Clearing all boxes keeps the last saved choice.
    ///
    /// - Parameter categories: Categories checked by the user.
    func selectCategories(_ categories: Set<PassageCategory>) {
        let validCategories = availableCategories.intersection(categories)
        guard validCategories != selectedCategories else { return }
        selectedCategories = validCategories
        if validCategories == availableCategories {
            userDefaults.removeObject(forKey: Self.selectedCategoriesKey)
        } else if !validCategories.isEmpty {
            let categoryNames = validCategories.map(\.rawValue).sorted()
            userDefaults.set(categoryNames, forKey: Self.selectedCategoriesKey)
        }
        resetPreview()
    }

    /// Tries to find another passage. Keeps the current preview if none is available.
    func requestAnotherPassage() {
        previewState = .loading
        previewRequestID += 1
    }

    /// Loads a preview. Ignores the result if the user has since changed the filters.
    func loadPreview() async {
        guard !selectedCategories.isEmpty,
            let lengthSelection = PassageLengthSelection(upperBound: selectedCharacterLimit)
        else {
            previewState = .noMatchingPassage
            return
        }
        let requestID = previewRequestID
        let passageProvider = WikisourcePassageProvider(
            wikisourceClient: wikisourceClient, reviewedWorks: reviewedWorks,
            excludedTexts: previewedPassageTexts.union([currentPassageText]))
        do {
            let matchingPassage = try await passageProvider.fetchRandomPassage(
                preferredCategories: selectedCategories, length: lengthSelection)
            guard !Task.isCancelled, requestID == previewRequestID else { return }
            guard let matchingPassage else {
                previewState = previewPassage == nil ? .noMatchingPassage : .noMorePassages
                return
            }
            previewedPassageTexts.insert(matchingPassage.text)
            previewPassage = matchingPassage
            previewState = .ready
        } catch {
            guard !Task.isCancelled, requestID == previewRequestID else { return }
            previewState = .loadFailed
        }
    }

    /// Clears the old preview so the user cannot load it after changing the filters.
    private func resetPreview() {
        previewPassage = nil
        previewedPassageTexts.removeAll()
        requestAnotherPassage()
    }
}

#if DEBUG
extension OnlinePassagePicker {
    /// Sets the first frame before Xcode runs the sheet's loading task.
    ///
    /// - Parameter passage: The local sample to check against the selected length.
    func prepareForPreview(with passage: Passage) {
        guard let length = PassageLengthSelection(upperBound: selectedCharacterLimit) else { return }
        previewPassage = passage.selectPassage(for: length)
        previewState = previewPassage == nil ? .noMatchingPassage : .ready
    }
}
#endif
