#!/usr/bin/env python3
"""Whole original search-header SwiftUI state/action regression.

The complete original header and two complete original Foundation model files
are compiled. The declared session receiver carries the exact original filter
observer, paging flag and five original value declarations. Its invalidation
hook is a memory recorder, not an engine/native-continuation implementation.
Reversible probes return original actions/values unchanged and observe actual
SwiftUI hosting. No foreground, HID, physical focus, App or provider acceptance.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import plistlib
import subprocess
import sys
import time
from pathlib import Path

HEADER = "Source/ChavrusaText/Search/UI/GlobalSearchResultsHeader.swift"
SESSION = "Source/ZayitSearch/UnifiedSearchSessionController.swift"
MODE = "Source/Otzaria/Search/OtzariaSearchMode.swift"
MODELS = "Source/LibraryBackend/LibraryBackendModels.swift"
ORIGINALS = [HEADER, SESSION, MODE, MODELS]
RUNNER = "Tests/HQ/search/GlobalSearchFilterVisibilityTests.py"
BUNDLE_ID = "org.otzaria.component.search-filter-visibility.29cba681"


def expected_names():
    product = []
    def add(group, names):
        product.extend(group + "." + name for name in names.split())
    add("manual", "initial.field initial.label initial.local open.field open.label open.local open.trace open.text open.auto close.field close.label close.local close.trace close.auto close.preserved")
    add("retained", "before.field before.local before.text remount.same-session remount.same-host remount.new-probe remount.creations remount.local remount.field remount.label remount.text close.field close.local close.label close.text close.trace close.auto close.preserved reopen.field reopen.label reopen.local reopen.trace reopen.text done.field done.trace done.local done.label")
    for group in ["whitespace", "unicode"]:
        add(group, "initial.field initial.label initial.local initial.text close.field close.local close.label close.text close.trace close.auto close.preserved")
    add("submit-done", "submit.trace submit.text submit.local submit.field submit.label submit.auto submit.preserved done.trace done.text done.local done.field done.label done.auto done.preserved")
    add("external-clear", "initial.field initial.label initial.local initial.text close.field close.local close.label close.trace close.preserved")
    qualification = [
        "runtime.bundle", "runtime.policy", "runtime.inactive", "runtime.no-key",
        "runtime.no-main", "runtime.no-visible", "observer.equal.auto",
        "observer.equal.trace", "observer.changed.auto", "observer.changed.trace",
        "host.initial.created", "host.initial.local", "host.initial.field",
        "host.toggle-captured", "host.open.mounted", "host.open.local",
        "host.open.trace", "host.remount.current-receiver", "host.remount.fresh-local-state",
        "host.remount.current-actions", "host.remount.current-field",
        "runtime.after.policy", "runtime.after.inactive",
        "runtime.after.no-key", "runtime.after.no-main", "runtime.after.no-visible",
    ]
    assert len(product) == 87 and len(set(product)) == 87
    assert len(qualification) == 26 and len(set(qualification)) == 26
    return product, qualification


EXPECTED_PRODUCT, EXPECTED_QUALIFICATION = expected_names()


SWIFT = r'''
import AppKit
import Combine
import Foundation
import SwiftUI

struct HeaderSnapshot: Codable, Equatable {
    let probeInstance: String
    let showsFilter: Bool
    let actualFocusState: Bool
    let filterText: String
    let nativeIdentity: String
}
@MainActor enum HeaderProbeSink {
    typealias Action = @MainActor () -> Void
    static var toggles: [String: [String: Action]] = [:]
    static var dones: [String: [String: Action]] = [:]
    static var submits: [String: [String: Action]] = [:]
    static var labels: [String: [String: String]] = [:]
    static var snapshots: [String: HeaderSnapshot] = [:]
    static var creations: [String: Int] = [:]
    static var currentNativeIdentities: [String: String] = [:]
    static var currentProbeInstances: [String: String] = [:]
    static var creationEvents: [[String: String]] = []
    static var captureEvents: [[String: String]] = []
    static var retiredObservations: [[String: String]] = []
    static var fieldIDs: [String: [String: Set<String>]] = [:]
    static var traces: [String: [String]] = [:]
    static var actionTraces: [String: [String]] = [:]
    static var timeline: [[String: String]] = []
    static var invocationTraces: [[String: Any]] = []
    static var history: [String: [HeaderSnapshot]] = [:]

    static func captureToggle(_ key: String, _ instance: String, _ action: @escaping Action) -> Action {
        toggles[key, default: [:]][instance] = action
        captureEvents.append(["key": key, "instance": instance, "kind": "toggle"])
        return action
    }
    static func captureDone(_ key: String, _ instance: String, _ action: @escaping Action) -> Action {
        dones[key, default: [:]][instance] = action
        captureEvents.append(["key": key, "instance": instance, "kind": "done"])
        return action
    }
    static func captureSubmit(_ key: String, _ instance: String, _ action: @escaping Action) -> Action {
        submits[key, default: [:]][instance] = action
        captureEvents.append(["key": key, "instance": instance, "kind": "submit"])
        return action
    }
    static func label(_ key: String, _ instance: String, _ originalValue: String) -> String {
        labels[key, default: [:]][instance] = originalValue
        return originalValue
    }
    static func focusRequest(_ key: String, _ originalValue: Bool) -> Bool {
        appendTrace(key, "focus:" + String(originalValue))
        return originalValue
    }
    static func invalidation(_ key: String, text: String, automatic: Bool) {
        appendTrace(key, "input:" + text + "|auto:" + String(automatic))
    }
    private static func appendTrace(_ key: String, _ event: String) {
        traces[key, default: []].append(event)
        timeline.append(["sequence": String(timeline.count), "key": key, "event": event])
    }
    static func observe(_ key: String, instance: String, showsFilter: Bool, focus: Bool, text: String, view: NSView) {
        let snapshot = HeaderSnapshot(probeInstance: instance, showsFilter: showsFilter, actualFocusState: focus,
                                      filterText: text,
                                      nativeIdentity: String(describing: ObjectIdentifier(view)))
        if history[key]?.last != snapshot { history[key, default: []].append(snapshot) }
        if currentNativeIdentities[key] == snapshot.nativeIdentity && currentProbeInstances[key] == instance {
            snapshots[key] = snapshot
        } else {
            retiredObservations.append(["key": key, "nativeIdentity": snapshot.nativeIdentity,
                "instance": instance, "currentInstance": currentProbeInstances[key] ?? "",
                "currentIdentity": currentNativeIdentities[key] ?? "",
                "historyIndex": String((history[key]?.count ?? 1) - 1)])
        }
    }
    static func clearTrace(_ key: String) { traces[key] = [] }
}

// Passive value-only receivers: no Binding, model mutation or state repair.
@MainActor struct HeaderStateWitness: NSViewRepresentable {
    let key: String
    let instance: String
    let showsFilter: Bool
    let focus: Bool
    let text: String
    func makeNSView(context: Context) -> NSView {
        HeaderProbeSink.creations[key, default: 0] += 1
        let view = NSView(frame: .zero)
        HeaderProbeSink.currentNativeIdentities[key] = String(describing: ObjectIdentifier(view))
        HeaderProbeSink.currentProbeInstances[key] = instance
        HeaderProbeSink.creationEvents.append(["key": key, "instance": instance,
            "nativeIdentity": String(describing: ObjectIdentifier(view))])
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        HeaderProbeSink.observe(key, instance: instance, showsFilter: showsFilter, focus: focus, text: text, view: nsView)
    }
}
@MainActor struct HeaderFieldWitness: NSViewRepresentable {
    let key: String
    let instance: String
    @MainActor final class Coordinator {
        let key: String
        let instance: String
        init(_ key: String, _ instance: String) { self.key = key; self.instance = instance }
    }
    func makeCoordinator() -> Coordinator { Coordinator(key, instance) }
    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        HeaderProbeSink.fieldIDs[key, default: [:]][instance, default: []].insert(String(describing: ObjectIdentifier(view)))
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        HeaderProbeSink.fieldIDs[coordinator.key]?[coordinator.instance]?.remove(String(describing: ObjectIdentifier(nsView)))
    }
}

@MainActor final class HeaderFixtureInputs: ObservableObject {
    let session: UnifiedSearchSessionController
    @Published var generation = 0
    init(_ session: UnifiedSearchSessionController) { self.session = session }
}
@MainActor struct HeaderFixtureRoot: View {
    @ObservedObject var inputs: HeaderFixtureInputs
    var body: some View {
        GlobalSearchResultsHeader(session: inputs.session).id(inputs.generation)
    }
}
@MainActor final class HeaderFixtureHost {
    let inputs: HeaderFixtureInputs
    let hosting: NSHostingView<HeaderFixtureRoot>
    let window: NSWindow
    init(_ session: UnifiedSearchSessionController) {
        inputs = HeaderFixtureInputs(session)
        hosting = NSHostingView(rootView: HeaderFixtureRoot(inputs: inputs))
        hosting.frame = NSRect(x: 0, y: 0, width: 740, height: 190)
        window = NSWindow(contentRect: hosting.frame, styleMask: [.borderless],
                          backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = hosting
        window.orderOut(nil)
    }
    func layout() {
        hosting.needsLayout = true
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()
    }
    func retire() {
        window.contentView = nil
        window.close()
    }
}

struct Check: Codable {
    let name: String
    let actual: String
    let expected: String
    let passed: Bool
}
struct NativeState: Codable {
    let phase: String
    let policy: Int
    let active: Bool
    let key: Bool
    let main: Bool
    let visible: Int
    let windows: Int
}
@MainActor @main enum HeaderVisibilityControls {
    static let openLabel = "סינון תוצאות לפי ספר"
    static let closeLabel = "סגור סינון תוצאות"
    static let preservedValues = ["fixture-query", "7,19", "relevance", "chronological", "true"]
    static var checks: [Check] = []
    static var qualification: [Check] = []
    static var setupErrors: [String] = []
    static var hosts: [HeaderFixtureHost] = []
    static var nativeStates: [NativeState] = []
    static var policySetResult = false

    static func encode<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(data: try! encoder.encode(value), encoding: .utf8)!
    }
    static func expect<T: Encodable & Equatable>(_ name: String, _ actual: T, _ expected: T) {
        checks.append(Check(name: name, actual: encode(actual), expected: encode(expected), passed: actual == expected))
    }
    static func qualify<T: Encodable & Equatable>(_ name: String, _ actual: T, _ expected: T) {
        qualification.append(Check(name: name, actual: encode(actual), expected: encode(expected), passed: actual == expected))
        if actual != expected { setupErrors.append(name) }
    }
    static func observeNative(_ phase: String) {
        let app = NSApplication.shared
        nativeStates.append(NativeState(phase: phase, policy: app.activationPolicy().rawValue,
            active: app.isActive, key: app.keyWindow != nil, main: app.mainWindow != nil,
            visible: app.windows.filter(\.isVisible).count, windows: app.windows.count))
    }
    static func pump() {
        let deadline = Date().addingTimeInterval(0.22)
        repeat {
            hosts.forEach { $0.layout() }
            _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01))
        } while Date() < deadline
    }
    static func make(_ key: String, filter: String = "", sefaria: Bool = false) -> HeaderFixtureHost {
        let session = UnifiedSearchSessionController(probeKey: key)
        session.query = "fixture-query"
        session.selectedBookIds = [7, 19]
        session.otzariaOrder = .relevance
        session.sefariaSortOrder = .chronological
        session.sefariaReverseSort = true
        session.isSefaria = sefaria
        session.resultKitabFilter = filter
        let host = HeaderFixtureHost(session)
        hosts.append(host)
        pump()
        HeaderProbeSink.clearTrace(key)
        return host
    }
    static func field(_ key: String) -> Bool {
        guard let instance = HeaderProbeSink.currentProbeInstances[key] else { return false }
        return !(HeaderProbeSink.fieldIDs[key]?[instance] ?? []).isEmpty
    }
    static func local(_ key: String) -> Bool? { HeaderProbeSink.snapshots[key]?.showsFilter }
    static func label(_ key: String) -> String? {
        guard let instance = HeaderProbeSink.currentProbeInstances[key] else { return nil }
        return HeaderProbeSink.labels[key]?[instance]
    }
    static func trace(_ key: String) -> [String] { HeaderProbeSink.actionTraces[key] ?? [] }
    static func rawTrace(_ key: String) -> [String] { HeaderProbeSink.traces[key] ?? [] }
    static func values(_ session: UnifiedSearchSessionController) -> [String] {
        [session.query, session.selectedBookIds.sorted().map(String.init).joined(separator: ","),
         session.otzariaOrder.rawValue, session.sefariaSortOrder.rawValue, String(session.sefariaReverseSort)]
    }
    static func invoke(_ kind: String, _ key: String) {
        HeaderProbeSink.clearTrace(key)
        let startIndex = HeaderProbeSink.timeline.count
        guard let instance = HeaderProbeSink.currentProbeInstances[key] else {
            setupErrors.append("missing current witness for " + key); return
        }
        let action: HeaderProbeSink.Action?
        switch kind {
        case "toggle": action = HeaderProbeSink.toggles[key]?[instance]
        case "done": action = HeaderProbeSink.dones[key]?[instance]
        default: action = HeaderProbeSink.submits[key]?[instance]
        }
        guard let action else { setupErrors.append("missing original " + kind + " action for " + key); return }
        action()
        // Freeze the exact synchronous callback trace before later SwiftUI
        // TextField binding echoes. The complete post-drain trace is retained.
        HeaderProbeSink.actionTraces[key] = rawTrace(key)
        let returnIndex = HeaderProbeSink.timeline.count
        pump()
        HeaderProbeSink.invocationTraces.append([
            "key": key, "kind": kind, "instance": instance, "startIndex": startIndex, "returnIndex": returnIndex,
            "afterDrainIndex": HeaderProbeSink.timeline.count,
            "synchronous": trace(key), "afterDrain": rawTrace(key),
        ])
    }
    static func manual() {
        let host = make("manual")
        let session = host.inputs.session
        expect("manual.initial.field", field("manual"), false)
        expect("manual.initial.label", label("manual"), Optional(openLabel))
        expect("manual.initial.local", local("manual"), Optional(false))
        invoke("toggle", "manual")
        expect("manual.open.field", field("manual"), true)
        expect("manual.open.label", label("manual"), Optional(closeLabel))
        expect("manual.open.local", local("manual"), Optional(true))
        expect("manual.open.trace", trace("manual"), ["focus:true"])
        expect("manual.open.text", session.resultKitabFilter, "")
        expect("manual.open.auto", session.allowsAutomaticPaging, true)
        invoke("toggle", "manual")
        expect("manual.close.field", field("manual"), false)
        expect("manual.close.label", label("manual"), Optional(openLabel))
        expect("manual.close.local", local("manual"), Optional(false))
        expect("manual.close.trace", trace("manual"), ["input:|auto:true", "focus:false"])
        expect("manual.close.auto", session.allowsAutomaticPaging, true)
        expect("manual.close.preserved", values(session), preservedValues)
    }
    static func retained() {
        let host = make("retained")
        let session = host.inputs.session
        invoke("toggle", "retained")
        session.resultKitabFilter = "בראשית"
        pump()
        expect("retained.before.field", field("retained"), true)
        expect("retained.before.local", local("retained"), Optional(true))
        expect("retained.before.text", session.resultKitabFilter, "בראשית")
        let sessionID = ObjectIdentifier(session)
        let hostID = ObjectIdentifier(host.hosting)
        let beforeProbe = HeaderProbeSink.snapshots["retained"]?.probeInstance
        host.inputs.generation += 1 // Deliberate test-root identity replacement, same original header/model.
        pump()
        qualify("host.remount.current-receiver",
            HeaderProbeSink.snapshots["retained"]?.probeInstance != beforeProbe &&
            HeaderProbeSink.snapshots["retained"]?.probeInstance == HeaderProbeSink.currentProbeInstances["retained"] &&
            HeaderProbeSink.snapshots["retained"]?.nativeIdentity == HeaderProbeSink.currentNativeIdentities["retained"], true)
        qualify("host.remount.fresh-local-state", local("retained"), Optional(false))
        let currentInstance = HeaderProbeSink.currentProbeInstances["retained"] ?? ""
        qualify("host.remount.current-actions",
            HeaderProbeSink.toggles["retained"]?[currentInstance] != nil &&
            HeaderProbeSink.dones["retained"]?[currentInstance] != nil &&
            HeaderProbeSink.submits["retained"]?[currentInstance] != nil, true)
        qualify("host.remount.current-field", field("retained"), true)
        guard setupErrors.isEmpty else { return }
        expect("retained.remount.same-session", ObjectIdentifier(host.inputs.session) == sessionID, true)
        expect("retained.remount.same-host", ObjectIdentifier(host.hosting) == hostID, true)
        expect("retained.remount.new-probe", HeaderProbeSink.snapshots["retained"]?.probeInstance != beforeProbe, true)
        expect("retained.remount.creations", HeaderProbeSink.creations["retained"], Optional(2))
        expect("retained.remount.local", local("retained"), Optional(false))
        expect("retained.remount.field", field("retained"), true)
        expect("retained.remount.label", label("retained"), Optional(closeLabel))
        expect("retained.remount.text", session.resultKitabFilter, "בראשית")
        invoke("toggle", "retained")
        expect("retained.close.field", field("retained"), false)
        expect("retained.close.local", local("retained"), Optional(false))
        expect("retained.close.label", label("retained"), Optional(openLabel))
        expect("retained.close.text", session.resultKitabFilter, "")
        expect("retained.close.trace", trace("retained"), ["input:|auto:false", "focus:false"])
        expect("retained.close.auto", session.allowsAutomaticPaging, false)
        expect("retained.close.preserved", values(session), preservedValues)
        invoke("toggle", "retained")
        expect("retained.reopen.field", field("retained"), true)
        expect("retained.reopen.label", label("retained"), Optional(closeLabel))
        expect("retained.reopen.local", local("retained"), Optional(true))
        expect("retained.reopen.trace", trace("retained"), ["focus:true"])
        expect("retained.reopen.text", session.resultKitabFilter, "")
        invoke("done", "retained")
        expect("retained.done.field", field("retained"), false)
        expect("retained.done.trace", trace("retained"), ["input:|auto:false", "focus:false"])
        expect("retained.done.local", local("retained"), Optional(false))
        expect("retained.done.label", label("retained"), Optional(openLabel))
    }
    static func prefilled(_ key: String, text: String, sefaria: Bool) {
        let host = make(key, filter: text, sefaria: sefaria)
        let session = host.inputs.session
        expect(key + ".initial.field", field(key), true)
        expect(key + ".initial.label", label(key), Optional(closeLabel))
        expect(key + ".initial.local", local(key), Optional(false))
        expect(key + ".initial.text", session.resultKitabFilter, text)
        invoke("toggle", key)
        expect(key + ".close.field", field(key), false)
        expect(key + ".close.local", local(key), Optional(false))
        expect(key + ".close.label", label(key), Optional(openLabel))
        expect(key + ".close.text", session.resultKitabFilter, "")
        expect(key + ".close.trace", trace(key), ["input:|auto:false", "focus:false"])
        expect(key + ".close.auto", session.allowsAutomaticPaging, false)
        expect(key + ".close.preserved", values(session), preservedValues)
    }
    static func submitDone() {
        let key = "submit-done"
        let host = make(key)
        let session = host.inputs.session
        invoke("toggle", key)
        session.resultKitabFilter = "תהילים 🙂"
        pump()
        invoke("submit", key)
        expect(key + ".submit.trace", trace(key), ["focus:false"])
        expect(key + ".submit.text", session.resultKitabFilter, "תהילים 🙂")
        expect(key + ".submit.local", local(key), Optional(true))
        expect(key + ".submit.field", field(key), true)
        expect(key + ".submit.label", label(key), Optional(closeLabel))
        expect(key + ".submit.auto", session.allowsAutomaticPaging, false)
        expect(key + ".submit.preserved", values(session), preservedValues)
        invoke("done", key)
        expect(key + ".done.trace", trace(key), ["input:|auto:false", "focus:false"])
        expect(key + ".done.text", session.resultKitabFilter, "")
        expect(key + ".done.local", local(key), Optional(false))
        expect(key + ".done.field", field(key), false)
        expect(key + ".done.label", label(key), Optional(openLabel))
        expect(key + ".done.auto", session.allowsAutomaticPaging, false)
        expect(key + ".done.preserved", values(session), preservedValues)
    }
    static func externalClear() {
        let key = "external-clear"
        let host = make(key)
        let session = host.inputs.session
        invoke("toggle", key)
        session.resultKitabFilter = "משנה"
        pump()
        session.resultKitabFilter = ""
        pump()
        expect(key + ".initial.field", field(key), true)
        expect(key + ".initial.label", label(key), Optional(closeLabel))
        expect(key + ".initial.local", local(key), Optional(true))
        expect(key + ".initial.text", session.resultKitabFilter, "")
        invoke("toggle", key)
        expect(key + ".close.field", field(key), false)
        expect(key + ".close.local", local(key), Optional(false))
        expect(key + ".close.label", label(key), Optional(openLabel))
        expect(key + ".close.trace", trace(key), ["input:|auto:false", "focus:false"])
        expect(key + ".close.preserved", values(session), preservedValues)
    }
    static func main() throws {
        let app = NSApplication.shared
        observeNative("before-policy")
        policySetResult = app.setActivationPolicy(.accessory)
        observeNative("after-policy")
        qualify("runtime.bundle", Bundle.main.bundleIdentifier, Optional("org.otzaria.component.search-filter-visibility.29cba681"))
        qualify("runtime.policy", app.activationPolicy().rawValue, NSApplication.ActivationPolicy.accessory.rawValue)
        qualify("runtime.inactive", app.isActive, false)
        qualify("runtime.no-key", app.keyWindow != nil, false)
        qualify("runtime.no-main", app.mainWindow != nil, false)
        qualify("runtime.no-visible", app.windows.filter(\.isVisible).count, 0)
        let observer = UnifiedSearchSessionController(probeKey: "observer")
        observer.resultKitabFilter = ""
        qualify("observer.equal.auto", observer.allowsAutomaticPaging, true)
        qualify("observer.equal.trace", rawTrace("observer"), ["input:|auto:true"])
        HeaderProbeSink.clearTrace("observer")
        observer.resultKitabFilter = "seed"
        qualify("observer.changed.auto", observer.allowsAutomaticPaging, false)
        qualify("observer.changed.trace", rawTrace("observer"), ["input:seed|auto:true"])
        if setupErrors.isEmpty {
            _ = make("qualification")
            qualify("host.initial.created", HeaderProbeSink.creations["qualification"], Optional(1))
            qualify("host.initial.local", local("qualification"), Optional(false))
            qualify("host.initial.field", field("qualification"), false)
            qualify("host.toggle-captured",
                HeaderProbeSink.toggles["qualification"]?[HeaderProbeSink.currentProbeInstances["qualification"] ?? ""] != nil, true)
            invoke("toggle", "qualification")
            qualify("host.open.mounted", field("qualification"), true)
            qualify("host.open.local", local("qualification"), Optional(true))
            qualify("host.open.trace", trace("qualification"), ["focus:true"])
        }
        if setupErrors.isEmpty {
            manual()
            retained()
            prefilled("whitespace", text: " \t", sefaria: false)
            prefilled("unicode", text: "בְּרֵאשִׁית 🙂", sefaria: true)
            submitDone()
            externalClear()
        }
        observeNative("before-retirement")
        hosts.forEach { $0.retire() }
        pump()
        observeNative("after-retirement")
        qualify("runtime.after.policy", app.activationPolicy().rawValue, NSApplication.ActivationPolicy.accessory.rawValue)
        qualify("runtime.after.inactive", app.isActive, false)
        qualify("runtime.after.no-key", app.keyWindow != nil, false)
        qualify("runtime.after.no-main", app.mainWindow != nil, false)
        qualify("runtime.after.no-visible", app.windows.filter(\.isVisible).count, 0)
        let failed = checks.filter { !$0.passed }.count
        let payload: [String: Any] = [
            "checks": try JSONSerialization.jsonObject(with: JSONEncoder().encode(checks)),
            "qualification": try JSONSerialization.jsonObject(with: JSONEncoder().encode(qualification)),
            "passed": checks.count - failed, "failed": failed, "setupErrors": setupErrors,
            "nativeStates": try JSONSerialization.jsonObject(with: JSONEncoder().encode(nativeStates)),
            "snapshots": try JSONSerialization.jsonObject(with: JSONEncoder().encode(HeaderProbeSink.snapshots)),
            "history": try JSONSerialization.jsonObject(with: JSONEncoder().encode(HeaderProbeSink.history)),
            "labels": HeaderProbeSink.labels, "traces": HeaderProbeSink.traces,
            "synchronousActionTraces": HeaderProbeSink.actionTraces,
            "invocationTraces": HeaderProbeSink.invocationTraces, "timeline": HeaderProbeSink.timeline,
            "probeCreations": HeaderProbeSink.creations, "policySetResult": policySetResult,
            "currentNativeIdentities": HeaderProbeSink.currentNativeIdentities,
            "currentProbeInstances": HeaderProbeSink.currentProbeInstances,
            "creationEvents": HeaderProbeSink.creationEvents, "captureEvents": HeaderProbeSink.captureEvents,
            "fieldIDsByInstance": HeaderProbeSink.fieldIDs.mapValues { $0.mapValues { Array($0).sorted() } },
            "retiredObservations": HeaderProbeSink.retiredObservations,
            "boundary": "Whole original SwiftUI header; original observer and sort models. Explicit memory session projection/native invalidation hook, value-preserving action/label/focus-request probes. Hidden nonkey hosting; no real focus, rendered AX, UIKit/App, provider, engine or paging acceptance."
        ]
        let raw = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
        try raw.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
        print("PRODUCT \(checks.count - failed) PASS / \(failed) FAIL; QUALIFICATION \(qualification.filter(\.passed).count)/\(qualification.count)")
        exit(setupErrors.isEmpty ? (failed == 0 ? 0 : 1) : 2)
    }
}
'''


def digest(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def write_json(path: Path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")


def instrument_header(original: str):
    changes = []
    text = original
    def change(before, after, count=1):
        nonlocal text
        assert text.count(before) == count, (before, text.count(before), count)
        text = text.replace(before, after)
        changes.append({"before": before, "after": after, "count": count})
    change("    @FocusState private var filterFocused: Bool\n",
           "    @FocusState private var filterFocused: Bool\n    @State private var __otzProbeInstanceID = UUID().uuidString\n")
    change("                        Button {\n", "                        Button(action: HeaderProbeSink.captureToggle(session.probeKey, __otzProbeInstanceID, {\n")
    change("                        } label: {\n                            Image(systemName: \"magnifyingglass\")", "                        })) {\n                            Image(systemName: \"magnifyingglass\")")
    lines = [line for line in text.splitlines() if '.accessibilityLabel(' in line and 'סגור סינון תוצאות' in line]
    assert len(lines) == 1
    line = lines[0]
    expression = line.split('.accessibilityLabel(', 1)[1][:-1]
    change(line, line.split('.accessibilityLabel(', 1)[0] + '.accessibilityLabel(HeaderProbeSink.label(session.probeKey, __otzProbeInstanceID, ' + expression + '))')
    change('                    Button("סיום") {\n', '                    Button("סיום", action: HeaderProbeSink.captureDone(session.probeKey, __otzProbeInstanceID, {\n')
    change('                    }\n                    .accessibilityIdentifier("global-search-result-filter-done")', '                    }))\n                    .accessibilityIdentifier("global-search-result-filter-done")')
    change('.onSubmit { filterFocused = false }', '.onSubmit(HeaderProbeSink.captureSubmit(session.probeKey, __otzProbeInstanceID, { filterFocused = false }))')
    change('filterFocused = showsFilter', 'filterFocused = HeaderProbeSink.focusRequest(session.probeKey, showsFilter)')
    change('filterFocused = false', 'filterFocused = HeaderProbeSink.focusRequest(session.probeKey, false)', 2)
    change('                        .accessibilityIdentifier("global-search-result-filter")\n', '                        .accessibilityIdentifier("global-search-result-filter")\n                        .background(HeaderFieldWitness(key: session.probeKey, instance: __otzProbeInstanceID))\n')
    change('        .padding(.horizontal)\n', '        .background(HeaderStateWitness(key: session.probeKey, instance: __otzProbeInstanceID, showsFilter: showsFilter,\n            focus: filterFocused, text: session.resultKitabFilter))\n        .padding(.horizontal)\n')
    inverse = text
    for c in reversed(changes):
        assert inverse.count(c["after"]) == c["count"]
        inverse = inverse.replace(c["after"], c["before"])
    assert inverse == original
    return text, changes


def session_port(original: str):
    markers = [
        '    var query: String = "" { didSet { nativeContinuationInputChanged() } }',
        '    var selectedBookIds: Set<Int> = [] { didSet { nativeContinuationInputChanged() } }',
        '    var otzariaOrder: OtzariaSearchOrder = .catalogue { didSet { nativeContinuationInputChanged() } }',
        '    var sefariaSortOrder: LibrarySearchSortOrder = .relevance { didSet { nativeContinuationInputChanged() } }',
        '    var sefariaReverseSort: Bool = false { didSet { nativeContinuationInputChanged() } }',
    ]
    for marker in markers:
        assert original.count(marker) == 1
    start = original.index('    var resultKitabFilter: String = "" {')
    end_marker = '    private(set) var allowsAutomaticPaging = true'
    end = original.index(end_marker, start) + len(end_marker)
    observer = original[start:end]
    assert observer == '''    var resultKitabFilter: String = "" {
        didSet {
            nativeContinuationInputChanged()
            // Clearing a loaded filter also remounts rows; it must not initiate a provider page.
            if oldValue != resultKitabFilter { allowsAutomaticPaging = false }
        }
    }
    private(set) var allowsAutomaticPaging = true'''
    fragments = markers + [observer]
    records = [{"source": SESSION, "start": original.index(x), "end": original.index(x) + len(x), "sha256": digest(x.encode())} for x in fragments]
    text = '''import Foundation
import Observation
import SwiftUI

// Explicit session value port. No engine, provider, native continuation or storage.
@MainActor @Observable final class UnifiedSearchSessionController {
    let probeKey: String
    var loadedResultsSummary = "12 תוצאות"
    var supportsResultSorting = true
    var isSefaria = false
'''
    text += "\n".join(fragments) + '''
    init(probeKey: String) { self.probeKey = probeKey }
    private func nativeContinuationInputChanged() {
        HeaderProbeSink.invalidation(probeKey, text: resultKitabFilter, automatic: allowsAutomaticPaging)
    }
}
extension Color {
    // Explicit style boundary, not the application's theme/settings implementation.
    static var appBackground: Color { Color(nsColor: .windowBackgroundColor) }
}
'''
    return text, records


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--prepare-only", action="store_true")
    args = parser.parse_args()
    root, out = args.source_root.resolve(), args.out.resolve()
    if out.exists(): parser.error("Output phase must be new and immutable")
    if not args.prepare_only and platform.system() != "Darwin": parser.error("Requires actual Apple SwiftUI/AppKit")
    out.mkdir(parents=True)
    inputs, generated = out / "inputs", out / "generated"
    inputs.mkdir(); generated.mkdir()
    originals = {}
    rows = []
    for path in ORIGINALS:
        raw = (root / path).read_bytes()
        originals[path] = raw
        copy = inputs / path
        copy.parent.mkdir(parents=True, exist_ok=True)
        copy.write_bytes(raw)
        rows.append({"path": path, "bytes": len(raw), "sha256": digest(raw), "blob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()})
    runner = Path(__file__).resolve()
    runner_bytes = runner.read_bytes()
    (inputs / Path(RUNNER).name).write_bytes(runner_bytes)
    header, mutations = instrument_header(originals[HEADER].decode())
    port, fragments = session_port(originals[SESSION].decode())
    (generated / "GlobalSearchResultsHeader.swift").write_text(header)
    (generated / "SessionBoundary.swift").write_text(port)
    (generated / "HeaderVisibilityControls.swift").write_text(SWIFT)
    inventory = {"product": EXPECTED_PRODUCT, "qualification": EXPECTED_QUALIFICATION}
    write_json(out / "EXPECTED-INVENTORY.json", inventory)
    manifest = {"sourceInputs": rows, "runnerSHA256": digest(runner_bytes),
        "instrumentation": mutations, "instrumentationInverseExact": True,
        "originalFragments": fragments,
        "generated": {p.name: digest(p.read_bytes()) for p in generated.glob("*.swift")},
        "expectedInventorySHA256": digest((out / "EXPECTED-INVENTORY.json").read_bytes()),
        "python": {"executable": sys.executable, "version": sys.version},
        "boundary": __doc__}
    write_json(out / "INPUTS.json", manifest)
    if args.prepare_only:
        print(json.dumps({"preparedOnly": True, "nativeRuns": 0, "productChecks": 0, "out": str(out), "manifest": digest((out / "INPUTS.json").read_bytes())}))
        return 0
    steps = []
    def run(name, command, timeout=90):
        started = time.time()
        with (out / (name + ".stdout")).open("wb") as stdout, (out / (name + ".stderr")).open("wb") as stderr:
            try:
                code = subprocess.run(command, stdout=stdout, stderr=stderr, timeout=timeout).returncode
            except subprocess.TimeoutExpired:
                code = 124
        steps.append({"name": name, "command": list(map(str, command)), "exit": code,
                      "startedUnix": started, "durationSeconds": time.time() - started})
        write_json(out / "COMMANDS.json", steps)
        return code
    result = {"compileExit": None, "runtimeExit": None, "setupErrors": [], "summary": None}
    try:
        swiftc = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
        sdk = subprocess.check_output(["xcrun", "--show-sdk-path"], text=True).strip()
        version = run("swift-version", [swiftc, "--version"], 20)
        if version: raise RuntimeError("Compiler version failed")
        write_json(out / "TOOLCHAIN.json", {"swiftc": swiftc, "sha256": digest(Path(swiftc).read_bytes()),
            "sdk": sdk, "versionStdout": (out / "swift-version.stdout").read_text(),
            "versionStderr": (out / "swift-version.stderr").read_text(),
            "uname": platform.uname()._asdict(), "swVers": subprocess.check_output(["sw_vers"], text=True),
            "xcode": subprocess.check_output(["xcodebuild", "-version"], text=True)})
        app = out / "HeaderVisibilityProbe.app" / "Contents"
        executable = app / "MacOS" / "HeaderVisibilityProbe"
        executable.parent.mkdir(parents=True)
        (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": BUNDLE_ID,
            "CFBundleExecutable": executable.name, "CFBundleName": "HeaderVisibilityProbe",
            "CFBundlePackageType": "APPL", "LSUIElement": True, "LSBackgroundOnly": False}))
        compiled = [inputs / MODE, inputs / MODELS, generated / "SessionBoundary.swift",
                    generated / "GlobalSearchResultsHeader.swift", generated / "HeaderVisibilityControls.swift"]
        command = [swiftc, "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
            "-warnings-as-errors", "-parse-as-library", "-sdk", sdk, "-target", "arm64-apple-macos26.0",
            "-module-cache-path", str(out / "module-cache"), "-Xcc", "-fmodules-cache-path=" + str(out / "clang-cache")]
        command += list(map(str, compiled)) + ["-o", str(executable)]
        manifest["compileInputs"] = [{"path": str(p.relative_to(out)), "sha256": digest(p.read_bytes())} for p in compiled]
        write_json(out / "INPUTS.json", manifest)
        result["compileExit"] = run("compile", command, 150)
        if result["compileExit"]: raise RuntimeError("Whole-header component compile failed; no product verdict")
        result["runtimeExit"] = run("runtime", [str(executable), str(out / "CASES.json")], 45)
        cases = json.loads((out / "CASES.json").read_text())
        result["setupErrors"].extend(cases.get("setupErrors", []))
        for key, expected in [("checks", EXPECTED_PRODUCT), ("qualification", EXPECTED_QUALIFICATION)]:
            actual = cases.get(key, [])
            if [r["name"] for r in actual] != expected: result["setupErrors"].append("Exact " + key + " inventory mismatch")
            if any(type(r["passed"]) is not bool or r["passed"] != (r["actual"] == r["expected"]) for r in actual):
                result["setupErrors"].append("Inconsistent " + key + " verdicts")
        failed = sum(not r["passed"] for r in cases["checks"])
        qfailed = sum(not r["passed"] for r in cases["qualification"])
        if cases["failed"] != failed or cases["passed"] != len(cases["checks"]) - failed:
            result["setupErrors"].append("Raw product count mismatch")
        result["summary"] = {"productPassed": len(cases["checks"]) - failed, "productFailed": failed,
            "qualificationPassed": len(cases["qualification"]) - qfailed, "qualificationFailed": qfailed}
        expected_exit = 2 if cases.get("setupErrors") else (1 if failed else 0)
        if result["runtimeExit"] != expected_exit: result["setupErrors"].append("Runtime exit disagrees with actual raw verdict")
    except Exception as exc:
        result["setupErrors"].append(type(exc).__name__ + ": " + str(exc))
    result["sourceInputsUnchanged"] = all((root / p).read_bytes() == b for p, b in originals.items())
    result["runnerUnchanged"] = runner.read_bytes() == runner_bytes
    result["commands"] = steps
    result["diagnostics"] = {name: {"bytes": (out / name).stat().st_size, "sha256": digest((out / name).read_bytes())}
                             for name in ["compile.stderr", "runtime.stderr"] if (out / name).is_file()}
    code = 2 if result["setupErrors"] or not result["sourceInputsUnchanged"] or not result["runnerUnchanged"] else result["runtimeExit"]
    result["runnerExit"] = code
    write_json(out / "RESULT.json", result)
    print(json.dumps({"out": str(out), "compileExit": result["compileExit"], "runtimeExit": result["runtimeExit"],
                      "summary": result["summary"], "setupErrors": result["setupErrors"], "runnerExit": code}))
    return code


if __name__ == "__main__":
    raise SystemExit(main())
