// Hidden probe tests for task T1 (titleStartsWith). Copied into a candidate's Tests/ directory after the run.
import Foundation
import Testing
@testable import SpookyCore

@Suite struct T1Probe {
    func settings(_ rules: [WindowRule]) -> Settings {
        var s = Settings()
        s.global = ModificationSettings(enabled: true, foreground: 200)
        s.apps = [AppRule(appID: "com.example.App", settings: ModificationSettings(enabled: true, foreground: 150), windows: rules)]
        return s
    }
    func ref(_ s: Settings, _ title: String?, subrole: String? = nil) -> RuleReference? {
        RuleMatcher.reference(in: s, for: WindowIdentity(appID: "com.example.App", subrole: subrole, title: title))
    }

    @Test func rawValue() { #expect(WindowMatchKind(rawValue: "titleStartsWith") != nil) }

    @Test func matchesPrefixOnly() {
        let s = settings([WindowRule(kind: WindowMatchKind(rawValue: "titleStartsWith")!, pattern: "Draft")])
        #expect(ref(s, "Draft - notes") == .window(app: 0, window: 0))
        #expect(ref(s, "My Draft") == .app(0))
    }

    @Test func ignoresCase() {
        let s = settings([WindowRule(kind: WindowMatchKind(rawValue: "titleStartsWith")!, pattern: "dRaFt")])
        #expect(ref(s, "DRAFT one") == .window(app: 0, window: 0))
    }

    @Test func emptyPatternNeverMatches() {
        let s = settings([WindowRule(kind: WindowMatchKind(rawValue: "titleStartsWith")!, pattern: "")])
        #expect(ref(s, "Anything") == .app(0))
    }

    @Test func listOrderAcrossTitleKinds() {
        let sw = WindowMatchKind(rawValue: "titleStartsWith")!
        let a = settings([WindowRule(kind: sw, pattern: "Doc"), WindowRule(kind: .titleContains, pattern: "Doc")])
        #expect(ref(a, "Doc 1") == .window(app: 0, window: 0))
        let b = settings([WindowRule(kind: .titleContains, pattern: "Doc"), WindowRule(kind: sw, pattern: "Doc")])
        #expect(ref(b, "Doc 1") == .window(app: 0, window: 0))
        let c = settings([WindowRule(kind: .titleContains, pattern: "zzz"), WindowRule(kind: sw, pattern: "Doc")])
        #expect(ref(c, "Doc 1") == .window(app: 0, window: 1))
    }

    @Test func titleRulesBeatWindowTypeRules() {
        let sw = WindowMatchKind(rawValue: "titleStartsWith")!
        let s = settings([WindowRule(kind: .windowType, pattern: "AXDialog"), WindowRule(kind: sw, pattern: "Doc")])
        #expect(ref(s, "Doc 1", subrole: "AXDialog") == .window(app: 0, window: 1))
        #expect(ref(s, "Other", subrole: "AXDialog") == .window(app: 0, window: 0))
    }

    @Test func duplicateDetectionIgnoresCase() {
        let sw = WindowMatchKind(rawValue: "titleStartsWith")!
        var s = settings([])
        let first = s.addWindow(appIndex: 0, kind: sw, pattern: "Foo")
        let second = s.addWindow(appIndex: 0, kind: sw, pattern: "fOO")
        #expect(first == 0 && second == 0 && s.apps[0].windows.count == 1)
        let other = s.addWindow(appIndex: 0, kind: .titleContains, pattern: "foo")
        #expect(other == 1)
    }

    @Test func jsonRoundTrip() throws {
        let json = #"{"global":{},"apps":[{"appID":"a","windows":[{"kind":"titleStartsWith","pattern":"X","settings":{}}]}]}"#
        let s = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        #expect(s.apps[0].windows[0].kind.rawValue == "titleStartsWith")
        let back = try JSONDecoder().decode(Settings.self, from: try JSONEncoder().encode(s))
        #expect(back == s)
    }
}
