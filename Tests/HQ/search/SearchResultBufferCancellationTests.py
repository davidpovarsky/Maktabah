#!/usr/bin/env python3
"""A bounded original SearchResultBuffer Task/Mutex component on macOS.

The six complete original files are compiled. The product's test copy adds two
scheduling observations and two read-only accessors, with an exact inverse.
Task.sleep, ContinuousClock, Mutex, item changes and callbacks stay original.
No application, search engine, database, clipboard, window or UI is executed.
"""

import argparse
import hashlib
import json
import os
import pathlib
import platform
import subprocess
import sys
import time

PRODUCT = "Source/Features/Search/Models/SearchResultBuffer.swift"
SOURCES = [
    PRODUCT,
    "Source/Features/Search/Models/SearchResultItem.swift",
    "Source/Features/Search/Models/CopyableResult.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/Extensions/NSAttributedString+Archiving.swift",
]

# Fixed independent payload/state oracles; qualification entries establish the
# actual scheduling preconditions, not application/engine acceptance.
EXPECTED = [
    ("qualified.sleep.timer_started", "true"),
    ("sleep.first_batch", "[[101]]"),
    ("qualified.sleep.replacement_started", "true"),
    ("qualified.sleep.original_task_cancelled", "true"),
    ("sleep.after_old_batches", "[[101]]"),
    ("sleep.after_old_pending", "[102]"),
    ("sleep.replacement_uncancelled", "true"),
    ("sleep.replacement_retained", "true"),
    ("sleep.final_batches", "[[101],[102]]"),
    ("sleep.final_pending", "[]"),
    ("sleep.final_timer_nil", "true"),
    ("qualified.sleep.identity_matches", "true"),
    ("qualified.race.successful_sleep_reached_drain", "true"),
    ("qualified.race.was_not_cancelled_at_gate", "true"),
    ("race.first_batch", "[[201]]"),
    ("qualified.race.original_task_cancelled", "true"),
    ("qualified.race.replacement_started", "true"),
    ("race.after_old_batches", "[[201]]"),
    ("race.after_old_pending", "[202]"),
    ("race.replacement_uncancelled", "true"),
    ("race.replacement_retained", "true"),
    ("race.final_batches", "[[201],[202]]"),
    ("race.final_pending", "[]"),
    ("race.final_timer_nil", "true"),
    ("qualified.race.identity_matches", "true"),
    ("qualified.manual.actual_caller_cancelled", "true"),
    ("manual.cancelled_caller_batches", "[[301]]"),
    ("manual.final_pending", "[]"),
    ("manual.final_timer_nil", "true"),
    ("manual.empty_flush_does_not_repeat", "[[301]]"),
    ("timer.batch_count", "1"),
    ("timer.input_order", "[[401,402,403]]"),
    ("timer.pending", "[]"),
    ("timer.timer_nil", "true"),
    ("timer.task_self_cancelled", "true"),
    ("timer.empty_flush_no_extra", "[[401,402,403]]"),
    ("threshold.before_count", "0"),
    ("threshold.same_task", "true"),
    ("threshold.first_batch", "[[501,502,503]]"),
    ("threshold.timer_nil", "true"),
    ("threshold.after_old_batch", "[[501,502,503]]"),
    ("threshold.next_explicit_batch", "[[501,502,503],[504]]"),
    ("threshold.pending", "[]"),
    ("qualified.minimum.actual_window", "true"),
    ("minimum.immediate_batches", "[]"),
    ("minimum.immediate_pending", "[601,602]"),
    ("minimum.timer_retained", "true"),
    ("minimum.timed_batch", "[[601,602]]"),
    ("minimum.elapsed_meets_contract", "true"),
    ("minimum.pending", "[]"),
    ("minimum.timer_nil", "true"),
    ("duplicates.batch", "[[701,701,702]]"),
    ("duplicates.empty_no_repeat", "[[701,701,702]]"),
    ("duplicates.pending", "[]"),
    ("duplicates.timer_nil", "true"),
    ("reentrant.batches", "[[801],[802]]"),
    ("reentrant.count", "2"),
    ("reentrant.pending", "[]"),
    ("reentrant.timer_nil", "true"),
    ("reentrant.payloads", '["801:Book 801:Text 801","802:Book 802:Text 802"]'),
    ("qualified.lifetime.started", "true"),
    ("lifetime.retained_by_started_timer", "true"),
    ("lifetime.released_after_join", "true"),
    ("qualified.no_gate_timeouts", "true"),
    ("qualified.timer_handles_joined", "14/14"),
    ("qualified.task_identities_distinct", "true"),
    ("qualified.no_alerts", "true"),
]

ACCESSORS = r'''
// COMPONENT ONLY: read existing state; never assign, cancel, drain or append.
extension SearchResultBuffer {
    func _componentTimer() -> Task<Void, Never>? {
        state.withLock { $0.flushTimer }
    }
    func _componentPendingBookIDs() -> [Int] {
        state.withLock { $0.items.map(\.bookId) }
    }
}
'''

SWIFT = r'''
import AppKit
import Foundation
import Synchronization
import Darwin

// Ancillary namespace needed to type-check the complete original CopyableResult.
// No copy/alert method is called by this component.
@MainActor enum ReusableFunc {
    static var alertCalls = 0
    static func showAlert(title: String, message: String) {
        alertCalls += 1
        fatalError("Unexpected unused original UI boundary")
    }
}

struct Expected: Codable { let name: String; let expected: String }
struct Check: Codable {
    let name: String
    let expected: String
    let actual: String
    let passed: Bool
}
struct ProbeEvent: Codable {
    let session: String
    let kind: String
    let ordinal: Int?
    let taskHash: Int?
    let cancelled: Bool
    let uptimeNS: UInt64
}
enum FixtureError: Error, CustomStringConvertible {
    case invalid(String)
    var description: String {
        switch self { case let .invalid(message): return message }
    }
}

func encoded(_ value: Any) -> String {
    String(data: try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
           encoding: .utf8)!
}
func bool(_ value: Bool) -> String { value ? "true" : "false" }
func currentTaskHash() -> Int? {
    // Only the copied integer escapes; the unsafe reference is not retained.
    withUnsafeCurrentTask { $0?.hashValue }
}

/// Process-local scheduling only. Every wait releases this separate condition.
/// It never holds, modifies or substitutes the product Mutex/state/clock.
final class BufferComponentProbe: @unchecked Sendable {
    static let shared = BufferComponentProbe()
    private let condition = NSCondition()
    private var target: ObjectIdentifier?
    private var session = ""
    private var ordinals: [Int: Int] = [:]
    private var holdStarts: Set<Int> = []
    private var holdDrains: Set<Int> = []
    private var releasedStarts: Set<Int> = []
    private var releasedDrains: Set<Int> = []
    private var starts: Set<Int> = []
    private var drains: [Int: Bool] = [:]
    private var events: [ProbeEvent] = []
    private var timedOut = false

    func configure(_ buffer: SearchResultBuffer, name: String,
                   startGates: Set<Int> = [], drainGates: Set<Int> = []) {
        condition.lock()
        defer { condition.unlock() }
        target = ObjectIdentifier(buffer)
        session = name
        ordinals = [:]
        starts = []
        drains = [:]
        holdStarts = startGates
        holdDrains = drainGates
        releasedStarts = []
        releasedDrains = []
    }

    private func record(_ kind: String, ordinal: Int?, taskHash: Int?) {
        events.append(ProbeEvent(session: session, kind: kind, ordinal: ordinal,
                                 taskHash: taskHash, cancelled: Task.isCancelled,
                                 uptimeNS: DispatchTime.now().uptimeNanoseconds))
    }

    func timerWillSleep(_ buffer: SearchResultBuffer) {
        condition.lock()
        defer { condition.unlock() }
        guard target == ObjectIdentifier(buffer) else { return }
        guard let taskHash = currentTaskHash() else {
            timedOut = true
            record("missing-task-context", ordinal: nil, taskHash: nil)
            return
        }
        let ordinal: Int
        if let existing = ordinals[taskHash] { ordinal = existing }
        else { ordinal = ordinals.count + 1; ordinals[taskHash] = ordinal }
        starts.insert(ordinal)
        record("before-original-sleep", ordinal: ordinal, taskHash: taskHash)
        condition.broadcast()
        let deadline = Date().addingTimeInterval(5)
        while holdStarts.contains(ordinal) && !releasedStarts.contains(ordinal) {
            if !condition.wait(until: deadline) {
                timedOut = true
                record("start-gate-timeout", ordinal: ordinal, taskHash: taskHash)
                break
            }
        }
        record("enter-original-sleep", ordinal: ordinal, taskHash: taskHash)
    }

    func beforeDrainLock(_ buffer: SearchResultBuffer) {
        condition.lock()
        defer { condition.unlock() }
        guard target == ObjectIdentifier(buffer) else { return }
        let taskHash = currentTaskHash()
        guard let hash = taskHash, let ordinal = ordinals[hash] else {
            record("manual-before-original-lock", ordinal: nil, taskHash: taskHash)
            return
        }
        drains[ordinal] = Task.isCancelled
        record("timer-before-original-lock", ordinal: ordinal, taskHash: hash)
        condition.broadcast()
        let deadline = Date().addingTimeInterval(5)
        while holdDrains.contains(ordinal) && !releasedDrains.contains(ordinal) {
            if !condition.wait(until: deadline) {
                timedOut = true
                record("drain-gate-timeout", ordinal: ordinal, taskHash: hash)
                break
            }
        }
        record("enter-original-lock", ordinal: ordinal, taskHash: hash)
    }

    private func wait(_ predicate: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(4)
        while !predicate() {
            if !condition.wait(until: deadline) { return false }
        }
        return true
    }
    func waitForStart(_ ordinal: Int) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        return wait { starts.contains(ordinal) }
    }
    func waitForDrain(_ ordinal: Int) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        return wait { drains[ordinal] != nil }
    }
    func cancellationAtDrain(_ ordinal: Int) -> Bool? {
        condition.lock()
        defer { condition.unlock() }
        return drains[ordinal]
    }
    func matches(_ task: Task<Void, Never>, ordinal: Int) -> Bool {
        condition.lock()
        defer { condition.unlock() }
        return ordinals[task.hashValue] == ordinal
    }
    func releaseStart(_ ordinal: Int) {
        condition.lock()
        releasedStarts.insert(ordinal)
        condition.broadcast()
        condition.unlock()
    }
    func releaseDrain(_ ordinal: Int) {
        condition.lock()
        releasedDrains.insert(ordinal)
        condition.broadcast()
        condition.unlock()
    }
    func releaseAll() {
        condition.lock()
        releasedStarts.formUnion(holdStarts)
        releasedDrains.formUnion(holdDrains)
        condition.broadcast()
        condition.unlock()
    }
    func summary() -> (events: [ProbeEvent], timedOut: Bool) {
        condition.lock()
        defer { condition.unlock() }
        return (events, timedOut)
    }
}

final class ValueSlot<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func get() -> Value { lock.lock(); defer { lock.unlock() }; return value }
    func set(_ value: Value) { lock.lock(); self.value = value; lock.unlock() }
}

final class BufferReference: @unchecked Sendable {
    private let lock = NSLock()
    private weak var value: SearchResultBuffer?
    func set(_ value: SearchResultBuffer?) { lock.lock(); self.value = value; lock.unlock() }
    func get() -> SearchResultBuffer? { lock.lock(); defer { lock.unlock() }; return value }
}

final class CallbackLog: @unchecked Sendable {
    private let lock = NSLock()
    private var batches: [[Int]] = []
    private var payloads: [String] = []
    private var instants: [ContinuousClock.Instant] = []
    func receive(_ items: [SearchResultItem]) {
        lock.lock()
        batches.append(items.map(\.bookId))
        payloads += items.map { "\($0.bookId):\($0.bookTitle):\($0.attributedText.string)" }
        instants.append(.now)
        lock.unlock()
    }
    func rows() -> [[Int]] { lock.lock(); defer { lock.unlock() }; return batches }
    func texts() -> [String] { lock.lock(); defer { lock.unlock() }; return payloads }
    func firstInstant() -> ContinuousClock.Instant? {
        lock.lock(); defer { lock.unlock() }; return instants.first
    }
}

final class CallerGate: @unchecked Sendable {
    private let condition = NSCondition()
    private var arrived = false
    private var released = false
    private var timeout = false
    func enter() {
        condition.lock()
        arrived = true
        condition.broadcast()
        let deadline = Date().addingTimeInterval(5)
        while !released {
            if !condition.wait(until: deadline) { timeout = true; break }
        }
        condition.unlock()
    }
    func waitForEntry() -> Bool {
        condition.lock()
        defer { condition.unlock() }
        let deadline = Date().addingTimeInterval(4)
        while !arrived {
            if !condition.wait(until: deadline) { return false }
        }
        return true
    }
    func release() {
        condition.lock(); released = true; condition.broadcast(); condition.unlock()
    }
    func didTimeOut() -> Bool {
        condition.lock(); defer { condition.unlock() }; return timeout
    }
}

@MainActor final class Harness {
    let expected: [Expected]
    var checks: [Check] = []
    var setupError: String?
    var callerGate: CallerGate?
    var handles: [(name: String, task: Task<Void, Never>, joined: Bool)] = []
    init(_ expected: [Expected]) { self.expected = expected }
    func check(_ name: String, _ actual: String) throws {
        guard checks.count < expected.count, expected[checks.count].name == name else {
            throw FixtureError.invalid("Unexpected ordered check \(name) at \(checks.count)")
        }
        let oracle = expected[checks.count]
        checks.append(Check(name: name, expected: oracle.expected, actual: actual,
                            passed: actual == oracle.expected))
    }
    func qualify(_ name: String, _ actual: Bool) throws {
        try check(name, bool(actual))
        guard actual else { throw FixtureError.invalid("Qualification failed: \(name)") }
    }
    func require(_ condition: Bool, _ message: String) throws {
        guard condition else { throw FixtureError.invalid(message) }
    }
    func timer(_ buffer: SearchResultBuffer, name: String) throws -> Task<Void, Never> {
        guard let task = buffer._componentTimer() else {
            throw FixtureError.invalid("Missing original timer: \(name)")
        }
        handles.append((name, task, false))
        return task
    }
    func add(_ task: Task<Void, Never>, name: String) { handles.append((name, task, false)) }
    func join(_ task: Task<Void, Never>) async {
        await task.value
        for index in handles.indices where handles[index].task == task {
            handles[index].joined = true
        }
    }
    func cleanup() async {
        callerGate?.release()
        BufferComponentProbe.shared.releaseAll()
        for entry in handles where !entry.joined { entry.task.cancel() }
        for entry in handles where !entry.joined { await join(entry.task) }
    }
}

func item(_ id: Int) -> SearchResultItem {
    SearchResultItem(archive: "component", tableName: "b\(id)", bookId: id,
                     bookTitle: "Book \(id)", page: id, part: 1,
                     attributedText: NSAttributedString(string: "Text \(id)"))
}

@MainActor func runCases(_ h: Harness) async throws {
    let probe = BufferComponentProbe.shared

    do {
        let log = CallbackLog()
        let b = SearchResultBuffer(batchSize: 50, flushInterval: .seconds(60),
                                   minFlushInterval: .seconds(60), onFlush: { log.receive($0) })
        probe.configure(b, name: "cancelled-sleep", startGates: [2], drainGates: [1])
        b.append(item(101))
        let old = try h.timer(b, name: "sleep-old")
        try h.qualify("qualified.sleep.timer_started", probe.waitForStart(1))
        b.flush()
        try h.check("sleep.first_batch", encoded(log.rows()))
        b.append(item(102))
        let replacement = try h.timer(b, name: "sleep-replacement")
        try h.qualify("qualified.sleep.replacement_started", probe.waitForStart(2))
        try h.qualify("qualified.sleep.original_task_cancelled", old.isCancelled)
        probe.releaseDrain(1)
        await h.join(old)
        try h.check("sleep.after_old_batches", encoded(log.rows()))
        try h.check("sleep.after_old_pending", encoded(b._componentPendingBookIDs()))
        try h.check("sleep.replacement_uncancelled", bool(!replacement.isCancelled))
        try h.check("sleep.replacement_retained", bool(b._componentTimer() == replacement))
        b.flush()
        probe.releaseStart(2)
        await h.join(replacement)
        try h.check("sleep.final_batches", encoded(log.rows()))
        try h.check("sleep.final_pending", encoded(b._componentPendingBookIDs()))
        try h.check("sleep.final_timer_nil", bool(b._componentTimer() == nil))
        try h.qualify("qualified.sleep.identity_matches",
                      probe.matches(old, ordinal: 1) && probe.matches(replacement, ordinal: 2))
    }

    do {
        let log = CallbackLog()
        let b = SearchResultBuffer(batchSize: 50, flushInterval: .milliseconds(30),
                                   minFlushInterval: .zero, onFlush: { log.receive($0) })
        probe.configure(b, name: "successful-sleep-before-lock", startGates: [2], drainGates: [1])
        b.append(item(201))
        let old = try h.timer(b, name: "race-old")
        try h.qualify("qualified.race.successful_sleep_reached_drain", probe.waitForDrain(1))
        try h.qualify("qualified.race.was_not_cancelled_at_gate",
                      probe.cancellationAtDrain(1) == false)
        b.flush()
        try h.check("race.first_batch", encoded(log.rows()))
        try h.qualify("qualified.race.original_task_cancelled", old.isCancelled)
        b.append(item(202))
        let replacement = try h.timer(b, name: "race-replacement")
        try h.qualify("qualified.race.replacement_started", probe.waitForStart(2))
        probe.releaseDrain(1)
        await h.join(old)
        try h.check("race.after_old_batches", encoded(log.rows()))
        try h.check("race.after_old_pending", encoded(b._componentPendingBookIDs()))
        try h.check("race.replacement_uncancelled", bool(!replacement.isCancelled))
        try h.check("race.replacement_retained", bool(b._componentTimer() == replacement))
        b.flush()
        probe.releaseStart(2)
        await h.join(replacement)
        try h.check("race.final_batches", encoded(log.rows()))
        try h.check("race.final_pending", encoded(b._componentPendingBookIDs()))
        try h.check("race.final_timer_nil", bool(b._componentTimer() == nil))
        try h.qualify("qualified.race.identity_matches",
                      probe.matches(old, ordinal: 1) && probe.matches(replacement, ordinal: 2))
    }

    do {
        let log = CallbackLog()
        let b = SearchResultBuffer(batchSize: 50, flushInterval: .seconds(60),
                                   minFlushInterval: .seconds(60), onFlush: { log.receive($0) })
        probe.configure(b, name: "cancelled-manual-caller", startGates: [1])
        b.append(item(301))
        let timer = try h.timer(b, name: "manual-timer")
        try h.require(probe.waitForStart(1), "Manual-case timer did not start")
        let gate = CallerGate()
        h.callerGate = gate
        let observedCancelled = ValueSlot(false)
        let caller = Task.detached {
            gate.enter()
            observedCancelled.set(Task.isCancelled)
            b.flush()
        }
        h.add(caller, name: "manual-cancelled-caller")
        try h.require(gate.waitForEntry(), "Manual caller did not enter gate")
        caller.cancel()
        gate.release()
        await h.join(caller)
        try h.qualify("qualified.manual.actual_caller_cancelled",
                      observedCancelled.get() && !gate.didTimeOut())
        try h.check("manual.cancelled_caller_batches", encoded(log.rows()))
        try h.check("manual.final_pending", encoded(b._componentPendingBookIDs()))
        try h.check("manual.final_timer_nil", bool(b._componentTimer() == nil))
        probe.releaseStart(1)
        await h.join(timer)
        b.flush()
        try h.check("manual.empty_flush_does_not_repeat", encoded(log.rows()))
    }

    do {
        let log = CallbackLog()
        let b = SearchResultBuffer(batchSize: 50, flushInterval: .milliseconds(40),
                                   minFlushInterval: .zero, onFlush: { log.receive($0) })
        probe.configure(b, name: "ordinary-timer", startGates: [1])
        b.append(item(401))
        let timer = try h.timer(b, name: "ordinary-timer")
        b.append(item(402))
        b.append(item(403))
        probe.releaseStart(1)
        await h.join(timer)
        try h.check("timer.batch_count", String(log.rows().count))
        try h.check("timer.input_order", encoded(log.rows()))
        try h.check("timer.pending", encoded(b._componentPendingBookIDs()))
        try h.check("timer.timer_nil", bool(b._componentTimer() == nil))
        try h.check("timer.task_self_cancelled", bool(timer.isCancelled))
        b.flush()
        try h.check("timer.empty_flush_no_extra", encoded(log.rows()))
    }

    do {
        let log = CallbackLog()
        let b = SearchResultBuffer(batchSize: 3, flushInterval: .seconds(60),
                                   minFlushInterval: .zero, onFlush: { log.receive($0) })
        probe.configure(b, name: "batch-threshold", startGates: [1, 2])
        b.append(item(501))
        let timer = try h.timer(b, name: "threshold-old")
        try h.require(probe.waitForStart(1), "Threshold timer did not start")
        b.append(item(502))
        try h.check("threshold.before_count", String(log.rows().count))
        try h.check("threshold.same_task", bool(b._componentTimer() == timer))
        b.append(item(503))
        try h.check("threshold.first_batch", encoded(log.rows()))
        try h.check("threshold.timer_nil", bool(b._componentTimer() == nil))
        probe.releaseStart(1)
        await h.join(timer)
        try h.check("threshold.after_old_batch", encoded(log.rows()))
        b.append(item(504))
        let next = try h.timer(b, name: "threshold-next")
        try h.require(probe.waitForStart(2), "Next threshold timer did not start")
        b.flush()
        probe.releaseStart(2)
        await h.join(next)
        try h.check("threshold.next_explicit_batch", encoded(log.rows()))
        try h.check("threshold.pending", encoded(b._componentPendingBookIDs()))
    }

    do {
        let log = CallbackLog()
        let created = ContinuousClock.now
        let b = SearchResultBuffer(batchSize: 2, flushInterval: .seconds(60),
                                   minFlushInterval: .milliseconds(250), onFlush: { log.receive($0) })
        probe.configure(b, name: "minimum-interval", startGates: [1])
        b.append(item(601))
        let timer = try h.timer(b, name: "minimum-timer")
        b.append(item(602))
        try h.qualify("qualified.minimum.actual_window",
                      created.duration(to: .now) < .milliseconds(250))
        try h.check("minimum.immediate_batches", encoded(log.rows()))
        try h.check("minimum.immediate_pending", encoded(b._componentPendingBookIDs()))
        try h.check("minimum.timer_retained", bool(b._componentTimer() == timer))
        probe.releaseStart(1)
        await h.join(timer)
        try h.check("minimum.timed_batch", encoded(log.rows()))
        let elapsed = log.firstInstant().map { created.duration(to: $0) }
        try h.check("minimum.elapsed_meets_contract",
                    bool(elapsed.map { $0 >= .milliseconds(250) } ?? false))
        try h.check("minimum.pending", encoded(b._componentPendingBookIDs()))
        try h.check("minimum.timer_nil", bool(b._componentTimer() == nil))
    }

    do {
        let log = CallbackLog()
        let b = SearchResultBuffer(batchSize: 50, flushInterval: .seconds(60),
                                   minFlushInterval: .seconds(60), onFlush: { log.receive($0) })
        probe.configure(b, name: "duplicates-and-empty", startGates: [1])
        b.append(item(701))
        let timer = try h.timer(b, name: "duplicates-timer")
        try h.require(probe.waitForStart(1), "Duplicate timer did not start")
        b.append(item(701))
        b.append(item(702))
        b.flush()
        try h.check("duplicates.batch", encoded(log.rows()))
        b.flush()
        probe.releaseStart(1)
        await h.join(timer)
        try h.check("duplicates.empty_no_repeat", encoded(log.rows()))
        try h.check("duplicates.pending", encoded(b._componentPendingBookIDs()))
        try h.check("duplicates.timer_nil", bool(b._componentTimer() == nil))
    }

    do {
        let log = CallbackLog()
        let reference = BufferReference()
        let nested = ValueSlot<Task<Void, Never>?>(nil)
        let b = SearchResultBuffer(batchSize: 50, flushInterval: .seconds(60),
                                   minFlushInterval: .seconds(60)) { values in
            log.receive(values)
            if values.first?.bookId == 801, let current = reference.get() {
                current.append(item(802))
                nested.set(current._componentTimer())
                current.flush()
            }
        }
        reference.set(b)
        probe.configure(b, name: "reentrant-callback", startGates: [1, 2])
        b.append(item(801))
        let timer = try h.timer(b, name: "reentrant-first")
        try h.require(probe.waitForStart(1), "Reentrant timer did not start")
        b.flush()
        guard let next = nested.get() else { throw FixtureError.invalid("No nested original timer") }
        h.add(next, name: "reentrant-second")
        try h.require(probe.waitForStart(2), "Nested timer did not start")
        probe.releaseStart(1)
        probe.releaseStart(2)
        await h.join(timer)
        await h.join(next)
        try h.check("reentrant.batches", encoded(log.rows()))
        try h.check("reentrant.count", String(log.rows().count))
        try h.check("reentrant.pending", encoded(b._componentPendingBookIDs()))
        try h.check("reentrant.timer_nil", bool(b._componentTimer() == nil))
        try h.check("reentrant.payloads", encoded(log.texts()))
        reference.set(nil)
    }

    do {
        let log = CallbackLog()
        let weak = BufferReference()
        var owner: SearchResultBuffer? = SearchResultBuffer(
            batchSize: 50, flushInterval: .seconds(60),
            minFlushInterval: .seconds(60), onFlush: { log.receive($0) })
        weak.set(owner)
        probe.configure(owner!, name: "existing-weak-lifetime", startGates: [1])
        owner!.append(item(901))
        let timer = try h.timer(owner!, name: "lifetime-timer")
        try h.qualify("qualified.lifetime.started", probe.waitForStart(1))
        owner = nil
        try h.check("lifetime.retained_by_started_timer", bool(weak.get() != nil))
        timer.cancel()
        probe.releaseStart(1)
        await h.join(timer)
        try h.check("lifetime.released_after_join", bool(weak.get() == nil))
    }

    try h.qualify("qualified.no_gate_timeouts", !probe.summary().timedOut)
    try h.check("qualified.timer_handles_joined",
                "\(h.handles.filter(\.joined).count)/\(h.handles.count)")
    try h.qualify("qualified.task_identities_distinct",
                  Set(h.handles.map { $0.task.hashValue }).count == h.handles.count)
    try h.qualify("qualified.no_alerts", ReusableFunc.alertCalls == 0)
}

struct HandleRecord: Codable {
    let name: String
    let taskHash: Int
    let joined: Bool
    let cancelled: Bool
}
struct Receipt: Codable {
    let checks: [Check]
    let setupError: String?
    let probeEvents: [ProbeEvent]
    let probeTimedOut: Bool
    let handles: [HandleRecord]
    let scope: String
}

@main enum Runner {
    @MainActor static func main() async {
        let args = CommandLine.arguments
        guard args.count == 3 else { fatalError("expected fixture and receipt paths") }
        let expected = try! JSONDecoder().decode(
            [Expected].self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
        let h = Harness(expected)
        do { try await runCases(h) }
        catch { h.setupError = String(describing: error) }
        await h.cleanup()
        if h.checks.count != expected.count, h.setupError == nil {
            h.setupError = "Incomplete ordered inventory"
        }
        let state = BufferComponentProbe.shared.summary()
        let receipt = Receipt(
            checks: h.checks, setupError: h.setupError,
            probeEvents: state.events, probeTimedOut: state.timedOut,
            handles: h.handles.map {
                HandleRecord(name: $0.name, taskHash: $0.task.hashValue,
                             joined: $0.joined, cancelled: $0.task.isCancelled)
            },
            scope: "Six complete original Swift files; real Task.sleep, clock, Mutex, models and callbacks. Reversible scheduling-only probes/read-only accessors; unused fail-fast UI namespace. No App, engine, database, clipboard or UI execution.")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try! encoder.encode(receipt).write(to: URL(fileURLWithPath: args[2]))
        let product = h.checks.filter { !$0.name.hasPrefix("qualified.") }
        let qualification = h.checks.filter { $0.name.hasPrefix("qualified.") }
        print("PRODUCT \(product.filter(\.passed).count) PASS / \(product.filter { !$0.passed }.count) FAIL")
        print("QUALIFICATION \(qualification.filter(\.passed).count) PASS / \(qualification.filter { !$0.passed }.count) FAIL")
        if let error = h.setupError { fputs("SETUP \(error)\n", stderr) }
        exit(h.setupError != nil || qualification.contains { !$0.passed } ? 2 :
             product.contains { !$0.passed } ? 1 : 0)
    }
}
'''


def digest(data):
    return hashlib.sha256(data).hexdigest()


def instrument(original):
    """Add observations only; assert exact full-file inverse."""
    start = "                    guard let self else { return }\n"
    observed_start = start + "                    BufferComponentProbe.shared.timerWillSleep(self)\n"
    assert original.count(start) == 1
    assert "BufferComponentProbe" not in original
    transformed = original.replace(start, observed_start)
    prefix, tail = transformed.split("    func flush() {", 1)
    lock = "        state.withLock { s in\n"
    assert tail.count(lock) == 1
    observed_lock = "        BufferComponentProbe.shared.beforeDrainLock(self)\n" + lock
    transformed = prefix + "    func flush() {" + tail.replace(lock, observed_lock)
    suffix = "\n" + ACCESSORS
    transformed += suffix
    inverse = transformed.removesuffix(suffix).replace(observed_lock, lock).replace(observed_start, start)
    assert inverse == original
    return transformed, {
        "timer_observation": {"original": start, "compiled": observed_start},
        "lock_observation": {"original": lock, "compiled": observed_lock},
        "read_only_accessor_suffix": suffix,
        "whole_file_inverse_exact": True,
        "original_sha256": digest(original.encode()),
        "compiled_sha256": digest(transformed.encode()),
    }


def run_recorded(argv, output, name, timeout=120):
    started = time.time()
    try:
        result = subprocess.run(argv, capture_output=True, timeout=timeout)
        code, stdout, stderr, expired = result.returncode, result.stdout, result.stderr, False
    except subprocess.TimeoutExpired as error:
        code, stdout, stderr, expired = None, error.stdout or b"", error.stderr or b"", True
    (output / (name + ".stdout")).write_bytes(stdout)
    (output / (name + ".stderr")).write_bytes(stderr)
    return {
        "argv": argv, "returncode": code, "timeout": expired,
        "started_at": started, "finished_at": time.time(),
        "stdout_sha256": digest(stdout), "stderr_sha256": digest(stderr),
        "stdout_bytes": len(stdout), "stderr_bytes": len(stderr),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--swiftc", type=pathlib.Path, required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        raise SystemExit("The complete original model closure requires macOS/AppKit")
    args.repo = args.repo.resolve()
    args.output = args.output.absolute()
    args.swiftc = args.swiftc.absolute()
    args.output.mkdir(parents=True, exist_ok=False)
    started = time.time()
    original_hashes = {p: digest((args.repo / p).read_bytes()) for p in SOURCES}
    paths, transforms = [], []
    for relative in SOURCES:
        data = (args.repo / relative).read_bytes()
        target = args.output / "original-source" / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
        if relative == PRODUCT:
            body, transform = instrument(data.decode())
            transforms.append(transform)
            target = args.output / "compiled-source" / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(body.encode())
        paths.append(target)
    fixtures = [{"name": name, "expected": expected} for name, expected in EXPECTED]
    assert len(fixtures) == 67 and len({x["name"] for x in fixtures}) == 67
    assert sum(x["name"].startswith("qualified.") for x in fixtures) == 16
    fixture_bytes = (json.dumps(fixtures, ensure_ascii=False, indent=2) + "\n").encode()
    driver = args.output / "BufferControls.swift"
    driver.write_bytes(SWIFT.encode())
    (args.output / "EXPECTED-CONTROLS.json").write_bytes(fixture_bytes)
    runner = pathlib.Path(__file__).read_bytes()
    (args.output / "RUNNER.py").write_bytes(runner)
    inputs = {
        "sources": original_hashes, "runner_sha256": digest(runner),
        "generated": {
            "BufferControls.swift": digest(SWIFT.encode()),
            "EXPECTED-CONTROLS.json": digest(fixture_bytes),
        },
        "transformations": transforms, "whole_original_files": 6,
        "extracted_product_members": 0, "product_count": 51, "qualification_count": 16,
    }
    (args.output / "INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")
    sdk_record = run_recorded(["xcrun", "--show-sdk-path"], args.output, "sdk-path", 20)
    sdk = (args.output / "sdk-path.stdout").read_text().strip()
    result = {
        "started_at": started, "platform": platform.platform(),
        "sdk_path": sdk, "sdk_query": sdk_record,
        "swiftc": str(args.swiftc), "swiftc_sha256": digest(args.swiftc.read_bytes()),
        "input_manifest": inputs, "expected_controls": fixtures,
        "scope": "Original buffer Task/Mutex scheduling component; no App/engine/database/clipboard/UI acceptance.",
    }
    result["swift_version"] = run_recorded([str(args.swiftc), "--version"], args.output, "swift-version", 20)
    result["xcode_version"] = run_recorded(["xcodebuild", "-version"], args.output, "xcode-version", 20)
    executable = args.output / "BufferControls"
    command = [
        "nice", "-n", "10", str(args.swiftc), "-j", "1", "-swift-version", "6",
        "-strict-concurrency=complete", "-parse-as-library", "-sdk", sdk,
        "-module-cache-path", str(args.output / "module-cache"),
        *map(str, paths), str(driver), "-framework", "AppKit", "-o", str(executable),
    ]
    result["compile"] = run_recorded(command, args.output, "compile")
    if result["compile"]["returncode"] == 0:
        result["executable_sha256"] = digest(executable.read_bytes())
        result["runtime"] = run_recorded(
            [str(executable), str(args.output / "EXPECTED-CONTROLS.json"), str(args.output / "CASES.json")],
            args.output, "runtime", 45)
        case_path = args.output / "CASES.json"
        if case_path.exists():
            cases = json.loads(case_path.read_text())
            checks = cases["checks"]
            result["cases_sha256"] = digest(case_path.read_bytes())
            result["setup_error"] = cases.get("setupError")
            result["inventory_exact"] = [
                {"name": c["name"], "expected": c["expected"]} for c in checks
            ] == fixtures
            result["passed"] = sum(c["passed"] for c in checks)
            result["failed"] = sum(not c["passed"] for c in checks)
            for name, qualified in [("product", False), ("qualification", True)]:
                rows = [c for c in checks if c["name"].startswith("qualified.") == qualified]
                result[name] = {
                    "count": len(rows), "passed": sum(c["passed"] for c in rows),
                    "failed": sum(not c["passed"] for c in rows),
                }
        else:
            result.update(setup_error="Missing runtime receipt", inventory_exact=False)
    result["source_after"] = {p: digest((args.repo / p).read_bytes()) for p in SOURCES}
    result["inputs_unchanged"] = result["source_after"] == original_hashes and digest(pathlib.Path(__file__).read_bytes()) == inputs["runner_sha256"]
    result["finished_at"] = time.time()
    success = (
        all(result[k]["returncode"] == 0 for k in ["sdk_query", "swift_version", "xcode_version", "compile"])
        and result.get("runtime", {}).get("returncode") == 0
        and result.get("inventory_exact") is True and not result.get("setup_error")
        and result.get("product") == {"count": 51, "passed": 51, "failed": 0}
        and result.get("qualification") == {"count": 16, "passed": 16, "failed": 0}
        and result["inputs_unchanged"]
    )
    result["wrapper_expected_exit"] = 0 if success else 1
    (args.output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({k: result.get(k) for k in [
        "product", "qualification", "inventory_exact", "inputs_unchanged",
        "setup_error", "wrapper_expected_exit",
    ]}))
    return 0 if success else 1


if __name__ == "__main__":
    sys.exit(main())
