import Foundation
import Testing
@testable import GigSurCore

@Suite struct RegionTests {
    @Test func spanishCities() {
        #expect(Region.of("Barcelona, Spain").contains(.spain))
        #expect(Region.of("Sevilla").contains(.spain))
    }
    @Test func wholeWordsOnly() {
        // "Roseville" contains "sevill" but is in California.
        #expect(!Region.of("Roseville, CA").contains(.spain))
    }
    @Test func otherRegions() {
        #expect(Region.of("Amsterdam, Netherlands").contains(.netherlands))
        #expect(Region.of("San Francisco, CA").contains(.bayarea))
        #expect(Region.of("New York, NY").contains(.newyork))
    }
}

@Suite struct LanguageTests {
    private func profile(_ levels: [String: String]) -> Profile {
        var p = Profile()
        p.languages = ["English"] + levels.keys.map { $0.capitalized }
        p.languageLevels = levels
        return p
    }

    @Test func parsesLevels() {
        #expect(LangLevel(code: "B1") == .b1)
        #expect(LangLevel(code: "native") == .native)
        #expect(LangLevel(code: "Z9") == nil)
    }
    @Test func englishIsAssumedNative() {
        #expect(Profile().level("English") == .native)
        #expect(Profile().level("Spanish") == nil)
    }
    @Test func readsRequiredLevel() {
        let a = Analyzer.analyze(title: "Software Engineer", description: "Requirements: fluent Spanish is required.")
        #expect(a.languages.contains("Spanish"))
        #expect(a.requiredLevel("Spanish") == .c1)
    }
    @Test func optionalLanguagesAreIgnored() {
        let a = Analyzer.analyze(title: "Software Engineer Intern",
                                 description: "You are fluent in English. French and/or Spanish would be a plus.")
        #expect(!a.languages.contains("Spanish"))
        #expect(!a.languages.contains("French"))
    }
    @Test func eitherLanguageIsEnough() {
        let (langs, groups) = Analyzer.requiredLanguages(title: "Support Engineer",
                                                         description: "Fluent French or Spanish is required for this role.")
        #expect(Set(langs) == ["French", "Spanish"])
        #expect(groups.count == 1)
    }
    @Test func levelGapDecidesWhatIsHidden() {
        let p = profile(["spanish": "B1"])
        var a = JobAnalysis()
        a.languages = ["Spanish"]
        a.languageLevels = ["Spanish": "B2"]
        #expect(p.blockingLanguages(a).isEmpty)          // one level short: a stretch, still shown
        a.languageLevels = ["Spanish": "C1"]
        #expect(p.blockingLanguages(a) == ["Spanish"])   // two levels short: hidden
        a.languages = ["German"]; a.languageLevels = ["German": "B2"]
        #expect(p.blockingLanguages(a) == ["German"])    // not spoken
    }
}

@Suite struct ContactTests {
    @Test func emailPatterns() {
        #expect(ContactFinder.email(name: "Jane Doe", domain: "acme.com", pattern: "first.last") == "jane.doe@acme.com")
        #expect(ContactFinder.email(name: "Jane Doe", domain: "acme.com", pattern: "flast") == "jdoe@acme.com")
        #expect(ContactFinder.email(name: "Jane Doe", domain: "acme.com", pattern: "first") == "jane@acme.com")
    }
}

@Suite struct ImportTests {
    @Test func acceptsWrappedAndFencedJSON() throws {
        let text = """
        ```json
        {"applications": [{"company": "Stripe", "title": "Software Engineer", "status": "applied"}]}
        ```
        """
        let rows = try #require(AppImport.parse(Data(text.utf8)))
        #expect(rows.count == 1)
        #expect(rows.first?["company"] as? String == "Stripe")
    }
    @Test func acceptsPlainArray() throws {
        let rows = try #require(AppImport.parse(Data(#"[{"company": "A", "title": "B"}]"#.utf8)))
        #expect(rows.count == 1)
    }
}
