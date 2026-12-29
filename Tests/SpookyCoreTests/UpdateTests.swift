// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. New for macOS. This program is free software under the GNU
// GPL v3.0 or later, WITHOUT ANY WARRANTY; see the LICENSE file.
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing
@testable import SpookyCore

private func v(_ text: String) -> SemanticVersion { SemanticVersion(text)! }

// MARK: - Versions

@Suite struct SemanticVersionTests {
    @Test func parses() {
        #expect(v("1.1.0").numbers == [1, 1, 0])
        #expect(v("v2.0").numbers == [2, 0])
        #expect(v(" 1.2.3+build5 ").description == "1.2.3")
        #expect(v("1.2.0-beta.1").isPrerelease)
        #expect(!v("1.2.0").isPrerelease)
    }

    @Test func rejectsGarbage() {
        for text in ["", "v", "1..2", "a.b", "1.2.3.4.5", "1.-2", "1.2.x", "-beta", "1.0-", "99999999999.0"] {
            #expect(SemanticVersion(text) == nil, "\(text)")
        }
    }

    @Test func comparesNumerically() {
        #expect(v("1.10.0") > v("1.9.0"))
        #expect(v("1.1.0") > v("1.0.1"))
        #expect(v("2.0") > v("1.99.99"))
        #expect(v("1.0.2") < v("1.1.0"))
    }

    @Test func missingPartsCountAsZero() {
        #expect(v("1.1") == v("1.1.0"))
        #expect(v("1.1").hashValue == v("1.1.0.0").hashValue)
        #expect(!(v("1.1") < v("1.1.0")))
    }

    @Test func prereleaseIsBeforeRelease() {
        #expect(v("1.2.0-beta.1") < v("1.2.0"))
        #expect(v("1.2.0-beta.2") < v("1.2.0-beta.10"))
        #expect(v("1.2.0-beta") > v("1.1.9"))
    }

    @Test func appVersionIsValid() {
        #expect(SemanticVersion(AppInfo.version) != nil)
        #expect(v(AppInfo.version) >= v("1.1.0"))
    }
}

// MARK: - Release parsing

private func releaseJSON(tag: String = "v1.2.0", draft: Bool = false, prerelease: Bool = false,
                         assets: [(String, String)]? = nil, page: String = "https://github.com/thewyattbrocato/spooky-view-mac/releases/tag/v1.2.0") -> Data {
    let base = "https://github.com/thewyattbrocato/spooky-view-mac/releases/download/\(tag)/"
    let list = assets ?? [("SpookyView-1.2.0.dmg", base + "SpookyView-1.2.0.dmg"),
                          ("SpookyView-1.2.0.dmg.sha256", base + "SpookyView-1.2.0.dmg.sha256")]
    let payload: [String: Any] = [
        "tag_name": tag,
        "draft": draft,
        "prerelease": prerelease,
        "html_url": page,
        "body": "notes",
        "assets": list.map { ["name": $0.0, "browser_download_url": $0.1] },
    ]
    return try! JSONSerialization.data(withJSONObject: payload)
}

@Suite struct ReleaseParserTests {
    @Test func parsesAStableRelease() throws {
        let update = try ReleaseParser.parse(releaseJSON())
        #expect(update.version == v("1.2.0"))
        #expect(update.dmgName == "SpookyView-1.2.0.dmg")
        #expect(update.dmgURL.lastPathComponent == "SpookyView-1.2.0.dmg")
        #expect(update.checksumURL.lastPathComponent == "SpookyView-1.2.0.dmg.sha256")
        #expect(update.releasePageURL.absoluteString.hasSuffix("/releases/tag/v1.2.0"))
        #expect(update.hasTrustedLinks)
    }

    @Test func draftsAndPrereleasesAreNotOffered() {
        #expect(throws: ReleaseParseError.notStable) { try ReleaseParser.parse(releaseJSON(prerelease: true)) }
        #expect(throws: ReleaseParseError.notStable) { try ReleaseParser.parse(releaseJSON(draft: true)) }
        #expect(throws: ReleaseParseError.notStable) { try ReleaseParser.parse(releaseJSON(tag: "v1.3.0-rc1")) }
    }

    @Test func malformedAnswers() {
        for text in ["", "not json", "{}", #"{"tag_name":"latest"}"#, "[]", #"{"tag_name":5}"#] {
            #expect(throws: ReleaseParseError.malformed, "\(text)") { try ReleaseParser.parse(Data(text.utf8)) }
        }
    }

    @Test func needsBothAssetsWithExactNames() {
        let base = "https://github.com/thewyattbrocato/spooky-view-mac/releases/download/v1.2.0/"
        #expect(throws: ReleaseParseError.missingAssets) { try ReleaseParser.parse(releaseJSON(assets: [])) }
        #expect(throws: ReleaseParseError.missingAssets) {
            try ReleaseParser.parse(releaseJSON(assets: [("SpookyView-1.2.0.dmg", base + "SpookyView-1.2.0.dmg")]))
        }
        #expect(throws: ReleaseParseError.missingAssets) {
            try ReleaseParser.parse(releaseJSON(assets: [("SpookyView-1.1.0.dmg", base + "a"), ("SpookyView-1.1.0.dmg.sha256", base + "b")]))
        }
    }

    @Test func onlyTheProjectsOwnHttpsAssetsAreTrusted() {
        let good = "SpookyView-1.2.0.dmg"
        for bad in ["http://github.com/thewyattbrocato/spooky-view-mac/releases/download/v1.2.0/\(good)",
                    "https://evil.example/thewyattbrocato/spooky-view-mac/releases/download/v1.2.0/\(good)",
                    "https://github.com/someone-else/spooky-view-mac/releases/download/v1.2.0/\(good)",
                    "file:///tmp/\(good)"] {
            let data = releaseJSON(assets: [(good, bad), (good + ".sha256", bad + ".sha256")])
            #expect(throws: ReleaseParseError.missingAssets, "\(bad)") { try ReleaseParser.parse(data) }
        }
    }

    @Test func untrustedReleasePageFallsBackToTheReleasesPage() throws {
        let update = try ReleaseParser.parse(releaseJSON(page: "https://evil.example/x"))
        #expect(update.releasePageURL == AppInfo.releasesPageURL)
    }

    @Test func rejectsTraversalAndEncodedPathSeparatorsInAssetURLs() {
        let good = "SpookyView-1.2.0.dmg"
        let base = "https://github.com/\(AppInfo.repository)/releases/download/"
        let badURLs = [
            base + "../../../other/repo/releases/download/v1.2.0/\(good)",
            base + "%2e%2e/%2e%2e/%2e%2e/other/repo/releases/download/v1.2.0/\(good)",
            base + "%2E%2E/%2E%2E/other/repo/releases/download/v1.2.0/\(good)",
            base + "%2e./other/\(good)",
            base + ".%2e/other/\(good)",
            base + "..%2fother/repo/releases/download/v1.2.0/\(good)",
            base + "%252e%252e/other/\(good)",
            base + "./v1.2.0/\(good)",
            base + "%2e/v1.2.0/\(good)",
            base + "/v1.2.0/\(good)",
            base + "v1.2.0/..",
            base + "v1.2.0\\..\\other",
            base + "v1.2.0%5c..%5cother",
            base + "v1.2.0%00/\(good)",
            base + "v1.2.0/%ZZ/\(good)",
            base + "v1.2.0",
            base,
            "https://user:pass@github.com/\(AppInfo.repository)/releases/download/v1.2.0/\(good)",
            "https://github.com:8443/\(AppInfo.repository)/releases/download/v1.2.0/\(good)",
            "https://github%2ecom/\(AppInfo.repository)/releases/download/v1.2.0/\(good)",
        ]
        for bad in badURLs {
            let badDmg = releaseJSON(assets: [(good, bad), (good + ".sha256", base + "v1.2.0/\(good).sha256")])
            #expect(throws: ReleaseParseError.missingAssets, "dmg: \(bad)") { try ReleaseParser.parse(badDmg) }
            let badSum = releaseJSON(assets: [(good, base + "v1.2.0/\(good)"), (good + ".sha256", bad)])
            #expect(throws: ReleaseParseError.missingAssets, "checksum: \(bad)") { try ReleaseParser.parse(badSum) }
        }
        // Valid variants stay accepted.
        for valid in [
            base + "v1.2.0/\(good)",
            "https://GITHUB.COM/TheWyattBrocato/Spooky-View-Mac/releases/download/v1.2.0/\(good)",
            base + "v1.2.0+build/\(good)",
            base + "v1.2.0%2Bbuild/\(good)",
        ] {
            let data = releaseJSON(assets: [(good, valid), (good + ".sha256", base + "v1.2.0/\(good).sha256")])
            let parsed = try? ReleaseParser.parse(data)
            #expect(parsed != nil, "expected valid: \(valid)")
            #expect(parsed?.hasTrustedLinks == true, "expected trusted: \(valid)")
        }
    }

    @Test func traversalReleasePageFallsBackToTheReleasesPage() throws {
        let base = "https://github.com/\(AppInfo.repository)/"
        for bad in [
            base + "../other/repo",
            base + "releases/../../other/repo",
            base + "releases/%2e%2e/%2e%2e/other/repo",
            base + "releases/..%2fother/repo",
            base + "releases/%252e%252e/other",
            base + "releases/./latest",
            base + "releases//latest",
            base + "releases/tag/v1.2.0\\..\\other",
            base + "releases/tag/v1.2.0%5c..%5cother",
            base + "releases/tag/v1.2.0%00",
            "https://user:pass@github.com/\(AppInfo.repository)/releases/latest",
            "https://github.com:8443/\(AppInfo.repository)/releases/latest",
            "https://github%2ecom/\(AppInfo.repository)/releases/latest",
        ] {
            let update = try ReleaseParser.parse(releaseJSON(page: bad))
            #expect(update.releasePageURL == AppInfo.releasesPageURL, "page: \(bad)")
        }
        for valid in [
            base + "releases/tag/v1.2.0",
            base + "releases/latest",
            base + "releases/tag/v1.2.0/",
            base + "compare/v1.1.0...v1.2.0",
        ] {
            let update = try ReleaseParser.parse(releaseJSON(page: valid))
            #expect(update.releasePageURL.absoluteString == valid, "valid page: \(valid)")
        }
    }

    @Test func trustedURLValidationMatchesInvariantsOnGeneratedPaths() {
        let repo = AppInfo.repository
        let assetPrefix = "/\(repo.lowercased())/releases/download/"
        let pagePrefix = "/\(repo.lowercased())/"
        let safeSegments = ["v1.2.0", "SpookyView-1.2.0.dmg", "SpookyView-1.2.0.dmg.sha256",
                            "releases", "tag", "v1.2.0%2Bbuild", "v1.1.0...v1.2.0"]
        let badSegments = ["..", ".", "%2e%2e", "%2E%2E", "%2e.", ".%2e", "%2e",
                           "%252e%252e", "..%2fother", "a%5c..", "a\\b", "", "bad%00", "bad%ZZ"]
        let prefixes = [
            "https://github.com/\(repo)/releases/download/",
            "https://github.com/\(repo)/",
            "https://github.com/\(repo)/releases/tag/",
            "https://user@github.com/\(repo)/releases/download/",
            "https://github.com:8443/\(repo)/releases/download/",
            "https://github%2ecom/\(repo)/releases/download/",
            "http://github.com/\(repo)/releases/download/",
        ]

        func fullyDecoded(_ segment: String) -> String? {
            var current = segment
            for _ in 0..<8 {
                guard let next = current.removingPercentEncoding else { return nil }
                if next == current { return current }
                current = next
            }
            return nil
        }

        func checkPostcondition(_ url: URL, prefix: String, minTail: Int, seed: UInt64, input: String) {
            let comps = URLComponents(string: url.absoluteString)
            #expect(url.scheme == "https" && comps?.scheme == "https", "seed \(seed) \(input)")
            #expect(url.host?.lowercased() == "github.com", "seed \(seed) \(input)")
            #expect(comps?.percentEncodedHost?.lowercased() == "github.com", "seed \(seed) \(input)")
            #expect(comps?.user == nil && comps?.password == nil, "seed \(seed) \(input)")
            #expect(comps?.port == nil || comps?.port == 443, "seed \(seed) \(input)")
            let rawPath = comps?.percentEncodedPath ?? ""
            #expect(rawPath.lowercased().hasPrefix(prefix), "seed \(seed) \(input)")
            #expect(url.path.lowercased().hasPrefix(prefix), "seed \(seed) \(input)")
            #expect(url.standardized.path.lowercased().hasPrefix(prefix), "seed \(seed) \(input)")
            var segments = rawPath.dropFirst().split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            if segments.last == "" && minTail == 0 { segments.removeLast() }
            for seg in segments {
                let decoded = fullyDecoded(seg)
                #expect(decoded != nil && !seg.isEmpty, "seed \(seed) \(input)")
                if let decoded {
                    #expect(decoded != "." && decoded != "..", "seed \(seed) \(input)")
                    #expect(!decoded.contains("/") && !decoded.contains("\\") && !decoded.contains("\0"), "seed \(seed) \(input)")
                }
            }
            var tail = String(rawPath.dropFirst(prefix.count)).split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            if tail.last == "" && minTail == 0 { tail.removeLast() }
            #expect(tail.count >= minTail && tail.allSatisfy { !$0.isEmpty }, "seed \(seed) \(input)")
        }

        forAll(count: 600) { rng, seed in
            let prefix = prefixes.randomElement(using: &rng)!
            let count = Int.random(in: 0...4, using: &rng)
            let parts = (0..<count).map { _ in
                Bool.random(using: &rng)
                    ? safeSegments.randomElement(using: &rng)!
                    : badSegments.randomElement(using: &rng)!
            }
            let text = prefix + parts.joined(separator: "/")
            if let asset = ReleaseParser.trustedAssetURL(text) {
                checkPostcondition(asset, prefix: assetPrefix, minTail: 2, seed: seed, input: text)
            }
            if let page = ReleaseParser.trustedPageURL(text) {
                checkPostcondition(page, prefix: pagePrefix, minTail: 0, seed: seed, input: text)
            }
            // Safe segments under canonical prefixes are always accepted.
            let safeCount = Int.random(in: 2...4, using: &rng)
            let safeTail = (0..<safeCount).map { _ in safeSegments.randomElement(using: &rng)! }.joined(separator: "/")
            #expect(ReleaseParser.trustedAssetURL("https://github.com/\(repo)/releases/download/" + safeTail) != nil, "seed \(seed) \(safeTail)")
            #expect(ReleaseParser.trustedPageURL("https://github.com/\(repo)/" + safeTail) != nil, "seed \(seed) \(safeTail)")
        }
    }
}

// MARK: - Checking

private final class FakeClient: HTTPClient, @unchecked Sendable {
    var result: Result<HTTPResponse, Error>
    private(set) var requests: [URLRequest] = []
    init(_ result: Result<HTTPResponse, Error>) { self.result = result }
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        requests.append(request)
        return try result.get()
    }
}

/// Runs `during` while the request is under way.
private struct InterruptedClient: HTTPClient {
    let answer: Result<HTTPResponse, Error>
    let during: @Sendable () -> Void
    init(answer: Result<HTTPResponse, Error>, during: @escaping @Sendable () -> Void) {
        self.answer = answer
        self.during = during
    }
    func send(_ request: URLRequest) async throws -> HTTPResponse {
        during()
        return try answer.get()
    }
}

private func ok(_ data: Data, status: Int = 200) -> Result<HTTPResponse, Error> {
    .success(HTTPResponse(data: data, statusCode: status))
}

@Suite struct UpdateCheckerTests {
    private func check(_ client: FakeClient, current: String = "1.1.0") async -> CheckOutcome {
        await UpdateChecker(client: client, currentVersion: v(current)).check()
    }

    @Test func newerReleaseIsAvailable() async {
        let outcome = await check(FakeClient(ok(releaseJSON())))
        guard case .available(let update) = outcome else { Issue.record("\(outcome)"); return }
        #expect(update.version == v("1.2.0"))
    }

    @Test func sameOrOlderIsUpToDate() async {
        #expect(await check(FakeClient(ok(releaseJSON())), current: "1.2.0") == .upToDate)
        #expect(await check(FakeClient(ok(releaseJSON())), current: "1.3.0") == .upToDate)
    }

    @Test func prereleaseIsQuietlyIgnored() async {
        #expect(await check(FakeClient(ok(releaseJSON(prerelease: true)))) == .upToDate)
    }

    @Test func failuresAreClassified() async {
        #expect(await check(FakeClient(ok(Data(), status: 403))) == .failed(.rateLimited))
        #expect(await check(FakeClient(ok(Data(), status: 429))) == .failed(.rateLimited))
        #expect(await check(FakeClient(ok(Data(), status: 500))) == .failed(.badStatus(500)))
        #expect(await check(FakeClient(ok(Data(), status: 404))) == .failed(.badStatus(404)))
        #expect(await check(FakeClient(ok(Data("<html>".utf8)))) == .failed(.malformed))
        #expect(await check(FakeClient(.failure(URLError(.notConnectedToInternet)))) == .failed(.offline))
    }

    @Test func requestIsAPlainAnonymousGet() async {
        let client = FakeClient(ok(releaseJSON()))
        _ = await check(client)
        let request = client.requests[0]
        #expect(request.url == AppInfo.latestReleaseAPIURL)
        #expect(request.url?.absoluteString == "https://api.github.com/repos/thewyattbrocato/spooky-view-mac/releases/latest")
        #expect(request.httpMethod == "GET")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "SpookyViewMac/1.1.0")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.httpBody == nil)
        #expect(request.httpShouldHandleCookies == false)
        #expect(Set(request.allHTTPHeaderFields?.keys.map { $0 } ?? []) == ["Accept", "User-Agent"])
    }
}

// MARK: - Scheduling, state and the coordinator

@Suite struct UpdateScheduleTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func dueWhenNeverCheckedOrADayHasPassed() {
        #expect(UpdateSchedule.isDue(lastCheck: nil, now: now, disabled: false))
        #expect(UpdateSchedule.isDue(lastCheck: now.addingTimeInterval(-86_400), now: now, disabled: false))
        #expect(UpdateSchedule.isDue(lastCheck: now.addingTimeInterval(-90_000), now: now, disabled: false))
        #expect(!UpdateSchedule.isDue(lastCheck: now.addingTimeInterval(-86_399), now: now, disabled: false))
        #expect(!UpdateSchedule.isDue(lastCheck: now, now: now, disabled: false))
    }

    @Test func clockMovedBackCountsAsDue() {
        #expect(UpdateSchedule.isDue(lastCheck: now.addingTimeInterval(3600), now: now, disabled: false))
    }

    @Test func settingOffMeansNeverDue() {
        #expect(!UpdateSchedule.isDue(lastCheck: nil, now: now, disabled: true))
        #expect(!UpdateSchedule.isDue(lastCheck: now.addingTimeInterval(-999_999), now: now, disabled: true))
    }

    @Test func announcesEachVersionOnce() {
        #expect(UpdateSchedule.shouldAnnounce(v("1.2.0"), announced: nil))
        #expect(UpdateSchedule.shouldAnnounce(v("1.2.0"), announced: "1.1.5"))
        #expect(UpdateSchedule.shouldAnnounce(v("1.2.0"), announced: "garbage"))
        #expect(!UpdateSchedule.shouldAnnounce(v("1.2.0"), announced: "1.2.0"))
        #expect(!UpdateSchedule.shouldAnnounce(v("1.2.0"), announced: "1.2"))
    }
}

private final class Clock: @unchecked Sendable { var now = Date(timeIntervalSince1970: 1_800_000_000) }

@Suite struct UpdateCoordinatorTests {
    private func make(_ result: Result<HTTPResponse, Error>, current: String = "1.1.0")
        -> (UpdateCoordinator, FakeClient, MemoryKeyValueStore, Clock) {
        let client = FakeClient(result)
        let memory = MemoryKeyValueStore()
        let clock = Clock()
        let coordinator = UpdateCoordinator(checker: UpdateChecker(client: client, currentVersion: v(current)),
                                            state: UpdateStateStore(store: memory), now: { clock.now })
        return (coordinator, client, memory, clock)
    }

    @Test func checksOnceADay() async {
        let (c, client, _, clock) = make(ok(releaseJSON()))
        #expect(await c.runScheduledCheck(disabled: false) != nil)
        #expect(await c.runScheduledCheck(disabled: false) == nil)
        clock.now.addTimeInterval(3600)
        #expect(await c.runScheduledCheck(disabled: false) == nil)
        clock.now.addTimeInterval(86_400)
        #expect(await c.runScheduledCheck(disabled: false) != nil)
        #expect(client.requests.count == 2)
    }

    @Test func disabledSettingMakesNoRequest() async {
        let (c, client, _, _) = make(ok(releaseJSON()))
        #expect(await c.runScheduledCheck(disabled: true) == nil)
        #expect(client.requests.isEmpty)
    }

    @Test func announcesOncePerVersionButStaysAvailable() async {
        let (c, _, _, clock) = make(ok(releaseJSON()))
        let first = await c.runScheduledCheck(disabled: false)
        #expect(first?.announce == true)
        clock.now.addTimeInterval(90_000)
        let second = await c.runScheduledCheck(disabled: false)
        #expect(second?.announce == false)
        if case .available = second?.outcome {} else { Issue.record("still available") }
    }

    @Test func offlineIsRetriedAtTheNextTick() async {
        let (c, client, _, _) = make(.failure(URLError(.notConnectedToInternet)))
        #expect(await c.runScheduledCheck(disabled: false)?.outcome == .failed(.offline))
        #expect(await c.runScheduledCheck(disabled: false) != nil)
        #expect(client.requests.count == 2)
    }

    @Test func rateLimitWaitsForTheNextDay() async {
        let (c, client, _, _) = make(ok(Data(), status: 403))
        #expect(await c.runScheduledCheck(disabled: false)?.outcome == .failed(.rateLimited))
        #expect(await c.runScheduledCheck(disabled: false) == nil)
        #expect(client.requests.count == 1)
    }

    @Test func knownUpdateSurvivesARestartUntilInstalled() async {
        let (c, _, memory, _) = make(ok(releaseJSON()))
        #expect(c.knownUpdate() == nil)
        _ = await c.runScheduledCheck(disabled: false)
        #expect(c.knownUpdate()?.version == v("1.2.0"))
        // A new launch with the same stored state, still on 1.1.0:
        let restarted = UpdateCoordinator(checker: UpdateChecker(client: FakeClient(ok(Data())), currentVersion: v("1.1.0")),
                                          state: UpdateStateStore(store: memory))
        #expect(restarted.knownUpdate()?.version == v("1.2.0"))
        // After updating, the running version is 1.2.0 and nothing is offered.
        let updated = UpdateCoordinator(checker: UpdateChecker(client: FakeClient(ok(Data())), currentVersion: v("1.2.0")),
                                        state: UpdateStateStore(store: memory))
        #expect(updated.knownUpdate() == nil)
    }

    @Test func upToDateForgetsTheKnownUpdate() async {
        let (c, client, _, clock) = make(ok(releaseJSON()))
        _ = await c.runScheduledCheck(disabled: false)
        #expect(c.knownUpdate() != nil)
        // The release was withdrawn and the latest stable one is the running version again.
        let base = "https://github.com/thewyattbrocato/spooky-view-mac/releases/download/v1.1.0/"
        client.result = ok(releaseJSON(tag: "v1.1.0", assets: [("SpookyView-1.1.0.dmg", base + "SpookyView-1.1.0.dmg"),
                                                               ("SpookyView-1.1.0.dmg.sha256", base + "SpookyView-1.1.0.dmg.sha256")]))
        clock.now.addTimeInterval(90_000)
        #expect(await c.runScheduledCheck(disabled: false)?.outcome == .upToDate)
        #expect(c.knownUpdate() == nil)
    }

    @Test func manualCheckIgnoresSettingAndSchedule() async {
        let (c, client, _, _) = make(ok(releaseJSON()))
        _ = await c.runScheduledCheck(disabled: false)
        let outcome = await c.runManualCheck()
        if case .available = outcome {} else { Issue.record("\(outcome)") }
        #expect(client.requests.count == 2)
    }

    /// "Check for Updates…" is used while the daily check waits for its answer.
    @Test func scheduledCheckKeepsWhatAManualCheckSavedMeanwhile() async {
        let memory = MemoryKeyValueStore()
        let store = UpdateStateStore(store: memory)
        let client = InterruptedClient(answer: ok(releaseJSON())) {
            store.save(UpdateState(announcedVersion: "1.2.0"))
        }
        let c = UpdateCoordinator(checker: UpdateChecker(client: client, currentVersion: v("1.1.0")), state: store)
        #expect(await c.runScheduledCheck(disabled: false)?.announce == false)
        #expect(store.load().announcedVersion == "1.2.0")
    }

    @Test func tamperedStoredLinksAreIgnored() {
        let memory = MemoryKeyValueStore()
        let bad = AvailableUpdate(version: v("9.0.0"), releasePageURL: URL(string: "https://evil.example/")!,
                                  dmgURL: URL(string: "https://evil.example/a.dmg")!,
                                  checksumURL: URL(string: "https://evil.example/a.sha256")!)
        UpdateStateStore(store: memory).save(UpdateState(knownUpdate: bad))
        let c = UpdateCoordinator(checker: UpdateChecker(client: FakeClient(ok(Data())), currentVersion: v("1.1.0")),
                                  state: UpdateStateStore(store: memory))
        #expect(c.knownUpdate() == nil)
    }

    @Test func storedTraversalLinksAreIgnored() {
        let base = "https://github.com/\(AppInfo.repository)/releases/"
        let goodPage = URL(string: base + "tag/v9.0.0")!
        let goodDMG = URL(string: base + "download/v9.0.0/SpookyView-9.0.0.dmg")!
        let goodSum = URL(string: base + "download/v9.0.0/SpookyView-9.0.0.dmg.sha256")!
        let traversalAsset = URL(string: base + "download/../../../other/repo/releases/download/v9.0.0/SpookyView-9.0.0.dmg")!
        let encodedAsset = URL(string: base + "download/%2e%2e/%2e%2e/other/SpookyView-9.0.0.dmg")!
        let traversalPage = URL(string: base + "../../other/repo")!
        let cases = [
            AvailableUpdate(version: v("9.0.0"), releasePageURL: goodPage, dmgURL: traversalAsset, checksumURL: goodSum),
            AvailableUpdate(version: v("9.0.0"), releasePageURL: goodPage, dmgURL: encodedAsset, checksumURL: goodSum),
            AvailableUpdate(version: v("9.0.0"), releasePageURL: goodPage, dmgURL: goodDMG, checksumURL: traversalAsset),
            AvailableUpdate(version: v("9.0.0"), releasePageURL: traversalPage, dmgURL: goodDMG, checksumURL: goodSum),
        ]
        for bad in cases {
            let memory = MemoryKeyValueStore()
            UpdateStateStore(store: memory).save(UpdateState(knownUpdate: bad))
            let c = UpdateCoordinator(checker: UpdateChecker(client: FakeClient(ok(Data())), currentVersion: v("1.1.0")),
                                      state: UpdateStateStore(store: memory))
            #expect(c.knownUpdate() == nil, "\(bad)")
        }
    }

    @Test func stateRoundTripsAndBadDataFallsBack() {
        let memory = MemoryKeyValueStore()
        let store = UpdateStateStore(store: memory)
        let state = UpdateState(lastCheck: Date(timeIntervalSince1970: 5), announcedVersion: "1.2.0")
        store.save(state)
        #expect(store.load() == state)
        memory.set(Data("junk".utf8), forKey: UpdateStateStore.key)
        #expect(store.load() == UpdateState())
    }
}

@Suite struct UpdateSettingTests {
    @Test func disableFlagDefaultsToOffAndPersists() throws {
        #expect(Settings().disableUpdateCheck == false)
        let memory = MemoryKeyValueStore()
        var s = Settings()
        s.disableUpdateCheck = true
        try SettingsStore(store: memory).save(s)
        #expect(SettingsStore(store: memory).load().0.disableUpdateCheck)
    }

    @Test func oldDocumentsWithSkippedVersionStillLoad() {
        let memory = MemoryKeyValueStore()
        memory.set(Data(#"{"formatVersion":1,"settings":{"disableUpdateCheck":true,"skippedVersion":"1.0.5"}}"#.utf8),
                   forKey: SettingsStore.settingsKey)
        let (settings, result) = SettingsStore(store: memory).load()
        #expect(result == .loaded)
        #expect(settings.disableUpdateCheck)
    }
}

// MARK: - Checksums

@Suite struct ChecksumTests {
    let abc = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"

    private func temp(_ bytes: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sum-\(UUID().uuidString)")
        try Data(bytes.utf8).write(to: url)
        return url
    }

    @Test func parsesShasumLines() {
        let name = "SpookyView-1.2.0.dmg"
        #expect(Checksum.parseExpected(abc, fileName: name) == abc)
        #expect(Checksum.parseExpected(abc + "\n", fileName: name) == abc)
        #expect(Checksum.parseExpected("\(abc)  \(name)\n", fileName: name) == abc)
        #expect(Checksum.parseExpected("\(abc) *\(name)", fileName: name) == abc)
        #expect(Checksum.parseExpected(abc.uppercased() + "  " + name, fileName: name) == abc)
    }

    @Test func rejectsOtherFilesAndBadText() {
        let name = "SpookyView-1.2.0.dmg"
        #expect(Checksum.parseExpected("\(abc)  Other.dmg", fileName: name) == nil)
        #expect(Checksum.parseExpected("", fileName: name) == nil)
        #expect(Checksum.parseExpected("abc123", fileName: name) == nil)
        #expect(Checksum.parseExpected(String(repeating: "g", count: 64), fileName: name) == nil)
        #expect(Checksum.parseExpected("<html>Not Found</html>", fileName: name) == nil)
    }

    @Test func hashesAFile() throws {
        let url = try temp("abc")
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(try Checksum.sha256Hex(of: url) == abc)
    }

    @Test func verifyAcceptsAMatchAndRefusesAMismatch() throws {
        let url = try temp("abc")
        defer { try? FileManager.default.removeItem(at: url) }
        try Checksum.verify(file: url, expectedChecksumFile: "\(abc)  x.dmg", fileName: "x.dmg")
        #expect(throws: ChecksumError.self) {
            try Checksum.verify(file: url, expectedChecksumFile: String(repeating: "0", count: 64), fileName: "x.dmg")
        }
        #expect(throws: ChecksumError.unreadableChecksumFile) {
            try Checksum.verify(file: url, expectedChecksumFile: "nope", fileName: "x.dmg")
        }
    }
}

// MARK: - Installing

private final class FakeFS: InstallFileSystem {
    var present: Set<String> = []
    var writable = true
    var failCopy = false
    var failSwap = false
    var swapBringsWrongApp = false
    var failQuarantine = false
    private(set) var log: [String] = []

    func exists(_ url: URL) -> Bool { present.contains(url.path) }
    func isWritableDirectory(_ url: URL) -> Bool { writable }
    func copy(_ source: URL, to destination: URL) throws {
        log.append("copy \(source.lastPathComponent)->\(destination.lastPathComponent)")
        if failCopy { throw CocoaError(.fileWriteOutOfSpace) }
        present.insert(destination.path)
    }
    func swap(original: URL, with replacement: URL, backup: URL) throws {
        log.append("swap \(original.lastPathComponent)<-\(replacement.lastPathComponent) backup \(backup.lastPathComponent)")
        if failSwap { throw CocoaError(.fileWriteNoPermission) }
        present.remove(replacement.path)
        present.insert(backup.path)
        present.insert(original.path)
    }
    func removeQuarantine(from url: URL) throws {
        log.append("unquarantine \(url.lastPathComponent)")
        if failQuarantine { throw CocoaError(.fileWriteNoPermission) }
    }
    func remove(_ url: URL) throws {
        log.append("remove \(url.lastPathComponent)")
        present.remove(url.path)
    }
}

private final class FakeMounter: DiskImageMounter {
    var fail = false
    private(set) var mounted: [URL] = []
    private(set) var unmounted: [URL] = []
    let mountPoint = URL(fileURLWithPath: "/Volumes/Spooky")
    func mount(_ dmg: URL) throws -> URL {
        if fail { throw InstallError.mountFailed("boom") }
        mounted.append(dmg)
        return mountPoint
    }
    func unmount(_ mountPoint: URL) { unmounted.append(mountPoint) }
}

private final class FakeInspector: BundleInspector {
    var summaries: [String: BundleSummary] = [:]
    var afterSwap: BundleSummary?
    var swapped = false
    func summary(of app: URL) -> BundleSummary? {
        if swapped, app.path == "/Applications/SpookyView.app" { return afterSwap ?? summaries[app.path] }
        return summaries[app.path]
    }
}

@Suite struct InstallerTests {
    let expected = BundleSummary(identifier: "org.spookyviewformac.SpookyView", version: "1.2.0")
    let plan = InstallPlan(appURL: URL(fileURLWithPath: "/Applications/SpookyView.app"))

    private func make() -> (Installer, FakeFS, FakeMounter, FakeInspector) {
        let fs = FakeFS()
        fs.present = ["/Applications/SpookyView.app", "/Volumes/Spooky/SpookyView.app"]
        let mounter = FakeMounter()
        let inspector = FakeInspector()
        inspector.summaries["/Volumes/Spooky/SpookyView.app"] = expected
        inspector.summaries[plan.stagedURL.path] = expected
        inspector.summaries["/Applications/SpookyView.app"] = expected
        return (Installer(mounter: mounter, inspector: inspector, fileSystem: fs), fs, mounter, inspector)
    }

    @Test func planStagesNextToTheApp() {
        #expect(plan.stagedURL.deletingLastPathComponent().path == "/Applications")
        #expect(plan.backupURL.deletingLastPathComponent().path == "/Applications")
        #expect(plan.stagedURL != plan.backupURL)
    }

    @Test func happyPathStagesThenSwapsAndKeepsARollbackCopy() throws {
        let (installer, fs, mounter, _) = make()
        try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
        #expect(fs.log == ["copy SpookyView.app->.SpookyView-update.app",
                           "swap SpookyView.app<-.SpookyView-update.app backup .SpookyView-previous.app",
                           "unquarantine SpookyView.app"])
        #expect(fs.present.contains(plan.backupURL.path))
        #expect(!fs.present.contains(plan.stagedURL.path))
        #expect(mounter.unmounted == [mounter.mountPoint])
    }

    @Test func quarantineFailureDoesNotUndoTheUpdate() throws {
        let (installer, fs, _, _) = make()
        fs.failQuarantine = true
        try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
        #expect(fs.log.last == "unquarantine SpookyView.app")
    }

    @Test func quarantineIsNotClearedWhenTheSwapFails() {
        let (installer, fs, _, _) = make()
        fs.failSwap = true
        #expect(throws: InstallError.self) {
            try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
        }
        #expect(!fs.log.contains { $0.hasPrefix("unquarantine") })
    }

    @Test func quarantineCommandIsRecursiveAndTargetsOnlyThatFlag() {
        #expect(QuarantineCommand.arguments(path: "/Applications/SpookyView.app")
                == ["-dr", "com.apple.quarantine", "/Applications/SpookyView.app"])
    }

    @Test func leftoversAreRemovedAfterTheNewVersionStarts() throws {
        let (installer, fs, _, _) = make()
        try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
        installer.removeLeftovers(plan: plan)
        #expect(!fs.present.contains(plan.backupURL.path))
        #expect(fs.present.contains("/Applications/SpookyView.app"))
    }

    @Test func staleLeftoversFromAnEarlierAttemptAreClearedFirst() throws {
        let (installer, fs, _, _) = make()
        fs.present.insert(plan.stagedURL.path)
        fs.present.insert(plan.backupURL.path)
        try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
        #expect(Array(fs.log.prefix(2)).sorted() == ["remove .SpookyView-previous.app", "remove .SpookyView-update.app"])
    }

    @Test func unwritableLocationTouchesNothing() {
        let (installer, fs, mounter, _) = make()
        fs.writable = false
        #expect(throws: InstallError.notWritable) {
            try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
        }
        #expect(fs.log.isEmpty)
        #expect(mounter.mounted.isEmpty)
    }

    @Test func mountFailureTouchesNothing() {
        let (installer, fs, mounter, _) = make()
        mounter.fail = true
        #expect(throws: InstallError.mountFailed("boom")) {
            try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
        }
        #expect(fs.log.isEmpty)
    }

    @Test func imageWithoutTheAppIsRefusedAndUnmounted() {
        let (installer, fs, mounter, _) = make()
        fs.present.remove("/Volumes/Spooky/SpookyView.app")
        #expect(throws: InstallError.appNotInImage) {
            try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
        }
        #expect(fs.log.isEmpty)
        #expect(mounter.unmounted.count == 1)
    }

    @Test func wrongBundleIdentifierOrVersionIsRefused() {
        for wrong in [BundleSummary(identifier: "com.evil.App", version: "1.2.0"),
                      BundleSummary(identifier: expected.identifier, version: "1.1.9")] {
            let (installer, fs, mounter, inspector) = make()
            inspector.summaries["/Volumes/Spooky/SpookyView.app"] = wrong
            #expect(throws: InstallError.wrongBundle) {
                try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
            }
            #expect(fs.log.isEmpty)
            #expect(mounter.unmounted.count == 1)
        }
    }

    @Test func copyFailureLeavesTheInstalledAppAndCleansTheStage() {
        let (installer, fs, mounter, _) = make()
        fs.failCopy = true
        #expect(throws: InstallError.self) {
            try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
        }
        #expect(fs.present.contains("/Applications/SpookyView.app"))
        #expect(!fs.present.contains(plan.stagedURL.path))
        #expect(!fs.log.contains { $0.hasPrefix("swap") })
        #expect(mounter.unmounted.count == 1)
    }

    @Test func swapFailureLeavesTheInstalledAppAndCleansTheStage() {
        let (installer, fs, _, _) = make()
        fs.failSwap = true
        #expect(throws: InstallError.self) {
            try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
        }
        #expect(fs.present.contains("/Applications/SpookyView.app"))
        #expect(!fs.present.contains(plan.stagedURL.path))
    }

    @Test func stagedCopyThatDoesNotMatchIsNeverSwappedIn() {
        let (installer, fs, _, inspector) = make()
        inspector.summaries[plan.stagedURL.path] = BundleSummary(identifier: expected.identifier, version: "0.0.1")
        #expect(throws: InstallError.wrongBundle) {
            try installer.install(dmg: URL(fileURLWithPath: "/tmp/u.dmg"), plan: plan, expected: expected)
        }
        #expect(!fs.log.contains { $0.hasPrefix("swap") })
        #expect(!fs.present.contains(plan.stagedURL.path))
    }
}

// MARK: - Small pure pieces

@Suite struct UpdateHelpersTests {
    @Test func hdiutilPlistGivesTheMountPoint() {
        let plist = """
        <?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>system-entities</key><array>
        <dict><key>content-hint</key><string>GUID_partition_scheme</string><key>dev-entry</key><string>/dev/disk4</string></dict>
        <dict><key>dev-entry</key><string>/dev/disk4s1</string><key>mount-point</key><string>/private/tmp/m/dmg.AbC123</string></dict>
        </array></dict></plist>
        """
        #expect(HdiutilOutput.mountPoint(fromPlist: Data(plist.utf8))?.path == "/private/tmp/m/dmg.AbC123")
        #expect(HdiutilOutput.mountPoint(fromPlist: Data("junk".utf8)) == nil)
        #expect(HdiutilOutput.mountPoint(fromPlist: Data(#"<plist version="1.0"><dict/></plist>"#.utf8)) == nil)
    }

    @Test func attachIsReadOnlyAndNotBrowsable() {
        let args = HdiutilOutput.attachArguments(dmg: URL(fileURLWithPath: "/t/u.dmg"), mountParent: URL(fileURLWithPath: "/t/m"))
        #expect(args.contains("-readonly"))
        #expect(args.contains("-nobrowse"))
        #expect(args.contains("-noautoopen"))
        #expect(args.suffix(3) == ["-mountrandom", "/t/m", "/t/u.dmg"][...])
    }

    @Test func homebrewIsDetectedFromTheCaskroom() {
        #expect(InstallSource.isHomebrew { $0 == "/opt/homebrew/Caskroom/spooky-view" })
        #expect(InstallSource.isHomebrew { $0 == "/usr/local/Caskroom/spooky-view" })
        #expect(!InstallSource.isHomebrew { _ in false })
    }

    @Test func relaunchWaitsForTheOldProcessAndPassesValuesAsArguments() {
        let args = RelaunchCommand.arguments(pid: 42, appPath: "/Applications/My App's.app", oldVersion: "1.1.0")
        #expect(args.prefix(1) == ["-c"])
        #expect(args.suffix(4) == ["sh", "42", "/Applications/My App's.app", "1.1.0"])
        let script = args[1]
        #expect(script.contains("kill -0 \"$1\""))
        #expect(script.contains("--updated-from \"$3\""))
        #expect(!script.contains("My App"))
    }

    @Test func updatedFromLaunchArgument() {
        #expect(PostUpdateLogic.updatedFrom(arguments: ["/x/SpookyView"]) == nil)
        #expect(PostUpdateLogic.updatedFrom(arguments: ["/x/SpookyView", "--updated-from", "1.1.0"]) == "1.1.0")
        #expect(PostUpdateLogic.updatedFrom(arguments: ["/x/SpookyView", "--updated-from"]) == nil)
        #expect(PostUpdateLogic.updatedFrom(arguments: ["/x/SpookyView", "--updated-from", "evil; rm"]) == nil)
    }

    @Test func permissionGuidanceOnlyAfterAnUpdateWithAMissingPermission() {
        #expect(PostUpdateLogic.shouldShowPermissionGuidance(updatedFrom: "1.1.0", allPermissionsGranted: false))
        #expect(!PostUpdateLogic.shouldShowPermissionGuidance(updatedFrom: "1.1.0", allPermissionsGranted: true))
        #expect(!PostUpdateLogic.shouldShowPermissionGuidance(updatedFrom: nil, allPermissionsGranted: false))
    }

    @Test func onlyAppBundlesAreReplaced() {
        #expect(UpdateInstallLocation.canSelfReplace(bundleURL: URL(fileURLWithPath: "/Applications/SpookyView.app")))
        #expect(!UpdateInstallLocation.canSelfReplace(bundleURL: URL(fileURLWithPath: "/repo/.build/debug")))
    }
}

@Suite struct BundleReaderTests {
    private func writePlist(_ app: URL, id: String, version: String) throws {
        let contents = app.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleIdentifier": id, "CFBundleShortVersionString": version], format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))
    }

    @Test func rereadsTheBundleAfterItIsReplacedAtTheSamePath() throws {
        let app = FileManager.default.temporaryDirectory.appendingPathComponent("BundleReaderTests-\(UUID().uuidString).app")
        defer { try? FileManager.default.removeItem(at: app) }
        try writePlist(app, id: "com.example.app", version: "1.1.0")
        #expect(BundleReader().summary(of: app) == BundleSummary(identifier: "com.example.app", version: "1.1.0"))
        try writePlist(app, id: "com.example.app", version: "1.2.0")
        #expect(BundleReader().summary(of: app) == BundleSummary(identifier: "com.example.app", version: "1.2.0"))
    }

    @Test func missingOrIncompleteInfoPlistGivesNoSummary() throws {
        let app = FileManager.default.temporaryDirectory.appendingPathComponent("BundleReaderTests-\(UUID().uuidString).app")
        #expect(BundleReader().summary(of: app) == nil)
    }
}

@Suite struct InstallErrorTextTests {
    private let all: [InstallError] = [.notWritable, .mountFailed("boom"), .appNotInImage, .wrongBundle,
                                       .copyFailed("disk full"), .swapFailed("")]

    @Test func everyErrorIsExplainedInWords() {
        for language in [Language.english, .dutch] {
            for error in all {
                let text = error.explanation(language)
                #expect(text.contains(" ") && !text.contains("()"))
                #expect(!text.contains(String(describing: error)))
            }
        }
        #expect(InstallError.copyFailed("disk full").explanation(.english).contains("(disk full)"))
    }
}
