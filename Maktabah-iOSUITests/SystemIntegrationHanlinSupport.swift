import AppIntentsTesting
import Foundation
import XCTest

/// A disposable protocol peer, never a model-quality oracle or production key.
/// Its CA is installed only by the original freshly-created simulator owner.
struct SystemIntegrationHanlinInput: Decodable {
    let version: Int
    let fixtureID: String
    let caseID: String
    let token: String
    let sourceRevision: String
    let simulatorUDID: String
    let origin: URL
    let controlURL: URL
    let endpoint: URL
    let modelID: String
    let credential: String
    let credentialScope: String
    let question: String
    let answer: String
    let sourceSHA256: String
}

struct SystemIntegrationHanlinObservation: Decodable {
    struct Request: Decodable {
        let id: String
        let scenario: String
        let status: String
        let sourceSHA256: String
        let questionSHA256: String
        let tlsVersion: String
    }
    let fixtureID: String
    let token: String
    let modelAttemptCount: Int
    let activeRequests: Int
    let requests: [Request]
    let refusals: [String]
}

extension SystemIntegrationRuntimeBase {
    @MainActor
    func prepareHanlinRuntime() throws -> (SystemIntegrationRuntimeInput, SystemIntegrationHanlinInput) {
        let input = try prepareRuntime(productionWorkspace: true)
        let fixture = try XCTUnwrap(input.hanlin, "R6 requires the original admitted HTTPS peer")
        XCTAssertEqual(input.phase, "R6")
        XCTAssertEqual(fixture.version, 1)
        XCTAssertEqual(fixture.sourceRevision, input.sourceRevision)
        XCTAssertEqual(fixture.simulatorUDID, input.simulatorUDID)
        XCTAssertEqual(fixture.sourceSHA256, input.source.sourceSHA256)
        XCTAssertEqual(fixture.origin.scheme, "https")
        XCTAssertEqual(fixture.origin.host, "127.0.0.1")
        XCTAssertEqual(fixture.endpoint.host, fixture.origin.host)
        XCTAssertEqual(fixture.controlURL.host, fixture.origin.host)
        XCTAssertEqual(fixture.endpoint.port, fixture.origin.port)
        XCTAssertEqual(fixture.controlURL.port, fixture.origin.port)
        XCTAssertTrue(fixture.modelID.contains(fixture.token))
        XCTAssertTrue(fixture.credentialScope.hasPrefix("Synthetic fixture"))
        return (input, fixture)
    }

    @MainActor
    func hanlinControl(_ fixture: SystemIntegrationHanlinInput, _ change: [String: String] = [:]) async throws
        -> SystemIntegrationHanlinObservation {
        var request = URLRequest(url: fixture.controlURL, timeoutInterval: 5)
        if !change.isEmpty {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: change, options: [.sortedKeys])
        }
        // Normal URLSession trust, including the owned simulator's actual CA.
        // There is no trust delegate, certificate pin exception or HTTP fallback.
        let (bytes, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        let value = try JSONDecoder().decode(SystemIntegrationHanlinObservation.self, from: bytes)
        XCTAssertEqual(value.fixtureID, fixture.fixtureID)
        XCTAssertEqual(value.token, fixture.token)
        XCTAssertTrue(value.refusals.isEmpty, "The original SDK sent a refused request")
        let attachment = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
        attachment.name = "actual-r6-https-peer-observation"; attachment.lifetime = .keepAlways; add(attachment)
        return value
    }

    @MainActor
    func waitForHanlinPeer(_ fixture: SystemIntegrationHanlinInput, requestCount: Int,
                          active: Int, timeout: Duration = .seconds(10)) async throws
        -> SystemIntegrationHanlinObservation {
        let end = ContinuousClock.now.advanced(by: timeout)
        repeat {
            let observed = try await hanlinControl(fixture)
            if observed.requests.count == requestCount && observed.activeRequests == active {
                XCTAssertEqual(observed.modelAttemptCount, requestCount)
                return observed
            }
            try await Task.sleep(for: .milliseconds(100))
        } while ContinuousClock.now < end
        captureSystemState("failed-original-hanlin-peer-settlement")
        throw SystemIntegrationRuntimeFailure.condition("Original HTTPS requests did not reach the required state")
    }

    @MainActor
    func openOriginalHanlinConnectionForm() throws {
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        try element("otzaria-hanlin-global-launch", in: app).tap()
        _ = try element("otzaria-hanlin-connection-form", in: app)
    }

    @MainActor
    func saveOriginalHanlinConnection(_ fixture: SystemIntegrationHanlinInput) async throws -> AnyAppEntity {
        try openOriginalHanlinConnectionForm()
        replaceText(try element("otzaria-hanlin-service-address", in: app), with: fixture.endpoint.absoluteString)
        replaceText(try element("otzaria-hanlin-model", in: app), with: fixture.modelID)
        replaceText(try element("otzaria-hanlin-api-key", in: app), with: fixture.credential)
        let toggle = app.switches["system-hanlin-allow-background"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        XCTAssertEqual(toggle.value as? String, "0", "Background use must require a new explicit grant")
        toggle.tap()
        XCTAssertEqual(toggle.value as? String, "1")
        try element("otzaria-hanlin-connect", in: app).tap()
        try waitUntil("The original connection form completed", timeout: 40) {
            !self.app.otherElements["otzaria-hanlin-connection-form"].exists
        }
        try element("hanlin-presentation-close", in: app).tap()
        app.terminate(); XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
        let entity = definitions.entities["MaktabahHanlinConnectionEntity"]
        let matches = try await runWithTerminatedApp(named: "actual saved connection query") {
            try await entity.entities(matching: fixture.modelID)
        }
        XCTAssertEqual(matches.count, 1, "Choose the connection entered through the original native form")
        let result = try XCTUnwrap(matches.first)
        let actualModel: String = try result.model
        XCTAssertEqual(actualModel, fixture.modelID)
        let resolved = try await runWithTerminatedApp(named: "actual saved connection identifier resolution") {
            try await entity.entities(identifiers: [result.identifier.instanceIdentifier])
        }
        XCTAssertEqual(resolved.count, 1)
        XCTAssertEqual(resolved.first?.identifier.instanceIdentifier, result.identifier.instanceIdentifier)
        let peer = try await hanlinControl(fixture)
        XCTAssertEqual(peer.modelAttemptCount, 0, "Saving/querying a connection must not invoke a model")
        return result
    }

    @MainActor
    func disableOriginalHanlinConnection() throws {
        try openOriginalHanlinConnectionForm()
        try element("system-hanlin-disable-background", in: app).tap()
        XCTAssertFalse(app.buttons["system-hanlin-disable-background"].exists)
        try element("hanlin-presentation-close", in: app).tap()
        app.terminate(); XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
    }

    @MainActor
    func askOriginalHanlin(_ fixture: SystemIntegrationHanlinInput, passage: AnyAppEntity,
                          connection: AnyAppEntity) async throws -> String {
        let result = try await runWithTerminatedApp(definitions.intents["AskMaktabahPassageIntent"]
            .makeIntent(question: fixture.question, passage: passage, connection: connection))
        return try result.value
    }

    @MainActor
    func requireHanlinFailure(_ fixture: SystemIntegrationHanlinInput, passage: AnyAppEntity,
                              connection: AnyAppEntity, reason: String) async throws {
        var refused = false
        do {
            let value = try await askOriginalHanlin(fixture, passage: passage, connection: connection)
            XCTFail("\(reason) returned a result, including possible partial content: \(value.utf8.count) bytes")
        } catch {
            refused = true
            XCTAssertFalse(String(describing: error).contains(fixture.answer), "Errors cannot leak a partial answer")
            attachError(error, name: "actual-hanlin-\(reason)-refusal")
        }
        XCTAssertTrue(refused, "The actual system invocation must refuse \(reason)")
        requireHostTerminated(reason)
    }

    @MainActor
    func assertRenderedHanlinAnswer(_ element: XCUIElement, expected: String) throws {
        let direct = (element.value as? String) ?? element.label
        let children = element.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: "\n")
        XCTAssertTrue(direct == expected || children == expected,
            "The original native renderer must display the complete retained answer")
    }
}
