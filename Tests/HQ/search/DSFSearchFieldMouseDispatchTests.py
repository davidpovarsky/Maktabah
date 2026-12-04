#!/usr/bin/env python3
"""Qualify the whole original DSFSearchField at declared AppKit dispatch boundaries."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import platform
import subprocess
import sys
import time

PRODUCT = "Source/UI/macOS/Add-On View/SearchField/DSFSearchField.swift"
RUNNER = "Tests/HQ/search/DSFSearchFieldMouseDispatchTests.py"
EXPECTED_CASES = 81

HEADER = r"""
#ifndef OTZ_DSF_MOUSE_RECORDER_H
#define OTZ_DSF_MOUSE_RECORDER_H
#include <stdint.h>
int otz_install_recorders(void);
int otz_restore_recorders(void);
void otz_reset_records(void);
int otz_mouse_count(void);
uintptr_t otz_mouse_receiver(void);
uintptr_t otz_mouse_event(void);
int otz_menu_count(void);
uintptr_t otz_menu_view(void);
int otz_menu_positioning_is_nil(void);
double otz_menu_x(void);
double otz_menu_y(void);
double otz_menu_width(void);
int otz_menu_direction(void);
#endif
"""

RECORDER = r"""
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdint.h>
#include "Recorder.h"

// The only test substitutions are two native dispatch endpoints in this
// disposable process. No field editor or foreground menu is started.
static IMP originalMouse;
static IMP originalMenu;
static const char *mouseEncoding;
static const char *menuEncoding;
static int installed;
static int mouseCount;
static uintptr_t mouseReceiver;
static uintptr_t mouseEvent;
static int menuCount;
static uintptr_t menuView;
static int menuPositioningNil;
static double menuX;
static double menuY;
static double menuWidth;
static int menuDirection;

static void captureMouse(id receiver, SEL selector, NSEvent *event) {
    (void)selector;
    mouseCount += 1;
    mouseReceiver = (uintptr_t)(__bridge void *)receiver;
    mouseEvent = (uintptr_t)(__bridge void *)event;
}

static BOOL captureMenu(NSMenu *menu, SEL selector, NSMenuItem *item,
                        NSPoint location, NSView *view) {
    (void)selector;
    menuCount += 1;
    menuView = (uintptr_t)(__bridge void *)view;
    menuPositioningNil = item == nil;
    menuX = location.x;
    menuY = location.y;
    menuWidth = menu.minimumWidth;
    menuDirection = (int)menu.userInterfaceLayoutDirection;
    return YES;
}

int otz_install_recorders(void) {
    if (installed) { return 0; }
    Method mouse = class_getInstanceMethod([NSSearchField class], @selector(mouseDown:));
    Method menu = class_getInstanceMethod(
        [NSMenu class], @selector(popUpMenuPositioningItem:atLocation:inView:));
    if (mouse == NULL || menu == NULL) { return 0; }
    originalMouse = method_getImplementation(mouse);
    originalMenu = method_getImplementation(menu);
    mouseEncoding = method_getTypeEncoding(mouse);
    menuEncoding = method_getTypeEncoding(menu);
    if (originalMouse == NULL || originalMenu == NULL ||
        mouseEncoding == NULL || menuEncoding == NULL) { return 0; }
    class_replaceMethod([NSSearchField class], @selector(mouseDown:),
                        (IMP)captureMouse, mouseEncoding);
    class_replaceMethod([NSMenu class],
                        @selector(popUpMenuPositioningItem:atLocation:inView:),
                        (IMP)captureMenu, menuEncoding);
    installed = 1;
    return method_getImplementation(class_getInstanceMethod(
               [NSSearchField class], @selector(mouseDown:))) == (IMP)captureMouse &&
           method_getImplementation(class_getInstanceMethod(
               [NSMenu class], @selector(popUpMenuPositioningItem:atLocation:inView:))) == (IMP)captureMenu;
}

int otz_restore_recorders(void) {
    if (!installed) { return 0; }
    class_replaceMethod([NSSearchField class], @selector(mouseDown:),
                        originalMouse, mouseEncoding);
    class_replaceMethod([NSMenu class],
                        @selector(popUpMenuPositioningItem:atLocation:inView:),
                        originalMenu, menuEncoding);
    installed = 0;
    return method_getImplementation(class_getInstanceMethod(
               [NSSearchField class], @selector(mouseDown:))) == originalMouse &&
           method_getImplementation(class_getInstanceMethod(
               [NSMenu class], @selector(popUpMenuPositioningItem:atLocation:inView:))) == originalMenu;
}

void otz_reset_records(void) {
    mouseCount = 0;
    mouseReceiver = 0;
    mouseEvent = 0;
    menuCount = 0;
    menuView = 0;
    menuPositioningNil = 0;
    menuX = 0;
    menuY = 0;
    menuWidth = 0;
    menuDirection = -1;
}
int otz_mouse_count(void) { return mouseCount; }
uintptr_t otz_mouse_receiver(void) { return mouseReceiver; }
uintptr_t otz_mouse_event(void) { return mouseEvent; }
int otz_menu_count(void) { return menuCount; }
uintptr_t otz_menu_view(void) { return menuView; }
int otz_menu_positioning_is_nil(void) { return menuPositioningNil; }
double otz_menu_x(void) { return menuX; }
double otz_menu_y(void) { return menuY; }
double otz_menu_width(void) { return menuWidth; }
int otz_menu_direction(void) { return menuDirection; }
"""

SWIFT = r"""
import AppKit
import Foundation
import Darwin

// Ancillary application direction value only. The complete original control
// and all of its methods compile unchanged alongside this fixture.
@MainActor
enum MainWindow {
    static var rtl = false
}

private struct Check: Codable {
    let name: String
    let expected: String
    let actual: String
    let passed: Bool
}

private struct Report: Codable {
    let cases: [Check]
    let passed: Int
    let failed: Int
    let setupErrors: [String]
    let boundary: String
    let nilRecentsAutosave: Bool
    let foregroundWindowCreated: Bool
    let recordersRestored: Bool
}

private enum FixtureError: Error {
    case wrongArguments, recorderInstallation, unexpectedCell, invalidGeometry(String)
    case unexpectedAutosave, eventCreation, unexpectedCount(Int)
}

@MainActor
private final class CallbackCounts {
    var changes = 0
    var submits = 0
    var focus = 0
    var untouched: Bool { changes == 0 && submits == 0 && focus == 0 }
}

@MainActor
private final class Harness {
    var cases: [Check] = []
    var setupErrors: [String] = []
    var nextEvent = 100

    func expect<T: Equatable>(_ actual: T, _ expected: T, _ name: String) {
        cases.append(Check(name: name, expected: String(reflecting: expected),
                           actual: String(reflecting: actual), passed: actual == expected))
    }

    func event(field: DSFSearchField, point: NSPoint, clicks: Int = 1,
               flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
        nextEvent += 1
        let location = field.convert(point, to: nil)
        guard let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: location, modifierFlags: flags,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0,
            context: nil, eventNumber: nextEvent, clickCount: clicks, pressure: 1
        ) else { throw FixtureError.eventCreation }
        guard field.convert(event.locationInWindow, from: nil) == point else {
            throw FixtureError.invalidGeometry("native coordinate round trip")
        }
        return event
    }
}

@MainActor
private enum Controls {
    static let text = "Torah תורה بحث"

    static func identity(_ object: AnyObject) -> UInt {
        UInt(bitPattern: Unmanaged.passUnretained(object).toOpaque())
    }

    static func field(rtl: Bool) throws -> (DSFSearchField, CallbackCounts) {
        MainWindow.rtl = rtl
        let field = DSFSearchField(
            frame: NSRect(x: 0, y: 0, width: 260, height: 28),
            recentsAutosaveName: nil
        )
        guard field.recentsAutosaveName == nil else { throw FixtureError.unexpectedAutosave }
        field.userInterfaceLayoutDirection = rtl ? .rightToLeft : .leftToRight
        field.isEditable = true
        field.isSelectable = true
        field.searchTerm = text
        field.stringValue = text
        let callbacks = CallbackCounts()
        field.searchTermChangeCallback = { _ in callbacks.changes += 1 }
        field.searchSubmitCallback = { _ in callbacks.submits += 1 }
        field.onBecomeFirstResponder = { callbacks.focus += 1 }
        return (field, callbacks)
    }

    static func cell(_ field: DSFSearchField) throws -> NSSearchFieldCell {
        guard let cell = field.cell as? NSSearchFieldCell else { throw FixtureError.unexpectedCell }
        return cell
    }

    static func midpoint(_ rect: NSRect, _ name: String) throws -> NSPoint {
        guard rect.width > 0, rect.height > 0 else {
            throw FixtureError.invalidGeometry(name + " empty native rectangle")
        }
        return NSPoint(x: rect.midX, y: rect.midY)
    }

    static func forwarded(_ h: Harness, field: DSFSearchField, event: NSEvent,
                          callbacks: CallbackCounts, name: String,
                          includeNativeValue: Bool = true) {
        h.expect(otz_mouse_count(), 1, name + ".oneSuperclassDispatch")
        h.expect(otz_mouse_receiver() == identity(field), true, name + ".sameReceiver")
        h.expect(otz_mouse_event() == identity(event), true, name + ".sameEvent")
        h.expect(otz_menu_count(), 0, name + ".noPopup")
        let sameValue = field.searchTerm == text &&
            (!includeNativeValue || field.stringValue == text)
        h.expect(sameValue, true, name + ".valueUnchangedAtRecorderBoundary")
        h.expect(callbacks.untouched, true, name + ".callbacksUnchangedAtRecorderBoundary")
    }

    static func textClicks(_ h: Harness, rtl: Bool) throws {
        let direction = rtl ? "rtl" : "ltr"
        let modes: [(String, Int, NSEvent.ModifierFlags)] = [
            ("single", 1, []), ("double", 2, []), ("shift", 1, [.shift])
        ]
        for (label, clicks, flags) in modes {
            let (field, callbacks) = try field(rtl: rtl)
            let cell = try cell(field)
            let point = try midpoint(cell.searchTextRect(forBounds: field.bounds), "text")
            guard field.bounds.contains(point),
                  !cell.searchButtonRect(forBounds: field.bounds).contains(point),
                  !cell.cancelButtonRect(forBounds: field.bounds).contains(point) else {
                throw FixtureError.invalidGeometry("text must exclude both native buttons")
            }
            let event = try h.event(field: field, point: point, clicks: clicks, flags: flags)
            otz_reset_records()
            field.mouseDown(with: event)
            forwarded(h, field: field, event: event, callbacks: callbacks,
                      name: "text." + direction + "." + label)
        }
    }

    static func cancel(_ h: Harness, rtl: Bool) throws {
        let (field, callbacks) = try field(rtl: rtl)
        let cell = try cell(field)
        let point = try midpoint(cell.cancelButtonRect(forBounds: field.bounds), "cancel")
        guard field.bounds.contains(point),
              !cell.searchButtonRect(forBounds: field.bounds).contains(point) else {
            throw FixtureError.invalidGeometry("cancel must exclude native search button")
        }
        let event = try h.event(field: field, point: point)
        otz_reset_records()
        field.mouseDown(with: event)
        forwarded(h, field: field, event: event, callbacks: callbacks,
                  name: "cancel." + (rtl ? "rtl" : "ltr"))
    }

    static func noCell(_ h: Harness, rtl: Bool) throws {
        let (field, callbacks) = try field(rtl: rtl)
        let saved = field.cell
        field.cell = nil
        defer { field.cell = saved }
        callbacks.changes = 0
        callbacks.submits = 0
        callbacks.focus = 0
        let point = NSPoint(x: field.bounds.midX, y: field.bounds.midY)
        let event = try h.event(field: field, point: point)
        otz_reset_records()
        field.mouseDown(with: event)
        // Do not read NSControl.stringValue while it has no native cell.
        forwarded(h, field: field, event: event, callbacks: callbacks,
                  name: "fallback." + (rtl ? "rtl" : "ltr"), includeNativeValue: false)
    }

    static func icon(_ h: Harness, rtl: Bool) throws {
        let (field, callbacks) = try field(rtl: rtl)
        let cell = try cell(field)
        let point = try midpoint(cell.searchButtonRect(forBounds: field.bounds), "search")
        guard field.bounds.contains(point),
              !cell.cancelButtonRect(forBounds: field.bounds).contains(point) else {
            throw FixtureError.invalidGeometry("search must exclude native cancel button")
        }
        let event = try h.event(field: field, point: point)
        otz_reset_records()
        field.mouseDown(with: event)
        let name = "icon." + (rtl ? "rtl" : "ltr")
        h.expect(otz_mouse_count(), 0, name + ".noSuperclassDispatch")
        h.expect(otz_menu_count(), 1, name + ".originalMenuPopup")
        h.expect(otz_menu_view() == identity(field), true, name + ".sameAnchorView")
        h.expect(otz_menu_positioning_is_nil(), 1, name + ".nilPositioningItem")
        h.expect(otz_menu_width(), Double(field.bounds.width), name + ".originalMenuWidth")
        h.expect(otz_menu_x(), Double(rtl ? field.bounds.maxX : field.bounds.minX),
                 name + ".originalHorizontalAnchor")
        h.expect(otz_menu_y(), Double(field.bounds.maxY + 8), name + ".originalVerticalAnchor")
        let expectedDirection = rtl ? NSUserInterfaceLayoutDirection.rightToLeft :
            NSUserInterfaceLayoutDirection.leftToRight
        h.expect(otz_menu_direction(), Int32(expectedDirection.rawValue), name + ".originalMenuDirection")
        h.expect(field.searchTerm == text && field.stringValue == text, true,
                 name + ".valueUnchangedAtRecorderBoundary")
        h.expect(callbacks.untouched, true, name + ".callbacksUnchangedAtRecorderBoundary")
    }

    static func run(_ h: Harness) throws {
        for rtl in [false, true] { try textClicks(h, rtl: rtl) }
        for rtl in [false, true] { try cancel(h, rtl: rtl) }
        for rtl in [false, true] { try noCell(h, rtl: rtl) }
        for rtl in [false, true] { try icon(h, rtl: rtl) }
        guard h.cases.count == 80 else { throw FixtureError.unexpectedCount(h.cases.count) }
    }
}

@main
private enum DSFMouseDispatchMain {
    @MainActor
    static func main() {
        let h = Harness()
        var installed = false
        var restored = false
        // Initialize AppKit without running an application loop or creating,
        // ordering, activating, or posting an event to any window.
        _ = NSApplication.shared.setActivationPolicy(.prohibited)
        do {
            guard CommandLine.arguments.count == 2 else { throw FixtureError.wrongArguments }
            let result = otz_install_recorders()
            installed = true
            guard result == 1 else { throw FixtureError.recorderInstallation }
            try Controls.run(h)
        } catch {
            h.setupErrors.append(String(describing: error))
        }
        if installed {
            restored = otz_restore_recorders() == 1
            h.expect(restored, true, "recorders.originalImplementationsRestored")
        }
        let passed = h.cases.filter(\.passed).count
        let failed = h.cases.count - passed
        let report = Report(
            cases: h.cases, passed: passed, failed: failed, setupErrors: h.setupErrors,
            boundary: "Whole original DSFSearchField, real AppKit objects/NSEvent/cell geometry. Process-local NSSearchField.mouseDown and NSMenu.popup recorders stop before native editing/menu presentation; MainWindow.rtl is a value port. No field-editor focus, rendered UI, window, HID, App, engine or persistence acceptance.",
            nilRecentsAutosave: true, foregroundWindowCreated: false,
            recordersRestored: restored
        )
        do {
            guard CommandLine.arguments.count == 2 else { throw FixtureError.wrongArguments }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            try encoder.encode(report).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
            print("\(passed) PASS / \(failed) FAIL; setup errors \(h.setupErrors.count)")
        } catch {
            FileHandle.standardError.write(Data("Report failure: \(error)\n".utf8))
            exit(2)
        }
        exit(h.setupErrors.isEmpty && restored ? (failed == 0 ? 0 : 1) : 2)
    }
}
"""


def sha(data):
    return hashlib.sha256(data).hexdigest()


def git_blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--phase", required=True)
    parser.add_argument("--base", required=True)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("This full original class component requires Apple AppKit")
    repo = args.repo.resolve()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs = []
    for path in [PRODUCT, RUNNER]:
        data = (repo / path).read_bytes()
        retained = out / "inputs" / path
        retained.parent.mkdir(parents=True, exist_ok=True)
        retained.write_bytes(data)
        inputs.append({"path": path, "bytes": len(data), "sha256": sha(data),
                       "git_blob": git_blob(data)})
    for name, text in [("Recorder.h", HEADER), ("Recorder.m", RECORDER), ("Cases.swift", SWIFT)]:
        (out / name).write_text(text)
    generated = [{"path": name, "bytes": (out / name).stat().st_size,
                  "sha256": sha((out / name).read_bytes())}
                 for name in ["Recorder.h", "Recorder.m", "Cases.swift"]]
    swiftc = subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()
    clang = subprocess.check_output(["xcrun", "--find", "clang"], text=True).strip()
    sdk = subprocess.check_output(["xcrun", "--sdk", "macosx", "--show-sdk-path"], text=True).strip()
    commands = []

    def command(name, argv):
        started = time.monotonic()
        result = subprocess.run(argv, capture_output=True, text=True, timeout=75)
        (out / (name + ".stdout.txt")).write_text(result.stdout)
        (out / (name + ".stderr.txt")).write_text(result.stderr)
        commands.append({"name": name, "argv": argv, "exit": result.returncode,
                         "seconds": time.monotonic() - started,
                         "stdoutSHA256": sha(result.stdout.encode()),
                         "stderrSHA256": sha(result.stderr.encode())})
        return result

    version = command("swift-version", [swiftc, "--version"])
    clang_version = command("clang-version", [clang, "--version"])
    xcode = command("xcode-version", ["xcodebuild", "-version"])
    c_object = out / "Recorder.o"
    native = command("compile-recorder", [
        clang, "-fobjc-arc", "-fmodules", "-fmodules-cache-path=" + str(out / "clang-module-cache"),
        "-Wall", "-Wextra", "-Werror", "-target", "arm64-apple-macos15.0",
        "-isysroot", sdk, "-c", str(out / "Recorder.m"), "-o", str(c_object),
    ])
    compiler_exit = None
    runtime_exit = None
    passed = failed = None
    validation_error = None
    wrapper_exit = native.returncode
    binary = out / "DSFMouseDispatchControls"
    if native.returncode == 0:
        compiled = command("compile-original", [
            swiftc, "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
            "-parse-as-library", "-j", "1", "-sdk", sdk, "-target", "arm64-apple-macos15.0",
            "-module-cache-path", str(out / "module-cache"),
            "-import-objc-header", str(out / "Recorder.h"),
            str(out / "inputs" / PRODUCT), str(out / "Cases.swift"), str(c_object),
            "-framework", "AppKit", "-o", str(binary),
        ])
        compiler_exit = compiled.returncode
        wrapper_exit = compiler_exit
        if compiler_exit == 0:
            runtime = command("runtime", [str(binary), str(out / "CASES.json")])
            runtime_exit = runtime.returncode
            wrapper_exit = runtime_exit
            try:
                report = json.loads((out / "CASES.json").read_text())
                rows = report["cases"]
                assert len(rows) == EXPECTED_CASES
                assert len({row["name"] for row in rows}) == EXPECTED_CASES
                assert all(type(row["passed"]) is bool for row in rows)
                assert report["setupErrors"] == []
                assert report["recordersRestored"] is True
                assert report["nilRecentsAutosave"] is True
                assert report["foregroundWindowCreated"] is False
                passed = sum(row["passed"] for row in rows)
                failed = len(rows) - passed
                assert (passed, failed) == (report["passed"], report["failed"])
                assert runtime_exit == (1 if failed else 0)
            except (AssertionError, KeyError, TypeError, ValueError, OSError) as error:
                validation_error = repr(error)
                wrapper_exit = wrapper_exit or 2
    unchanged = all(sha((repo / item["path"]).read_bytes()) == item["sha256"] for item in inputs)
    if not unchanged or any(c.returncode for c in [version, clang_version, xcode]):
        wrapper_exit = wrapper_exit or 2
    manifest = {
        "phase": args.phase, "base": args.base,
        "at": datetime.now(timezone.utc).isoformat(),
        "hostname": platform.node(), "platform": platform.platform(), "python": sys.executable,
        "inputs": inputs, "generated": generated, "commands": commands,
        "toolchain": {"swiftc": swiftc, "swiftcSHA256": sha(Path(swiftc).read_bytes()),
                      "clang": clang, "clangSHA256": sha(Path(clang).read_bytes()),
                      "sdk": sdk, "target": "arm64-apple-macos15.0", "jobs": 1},
        "wholeOriginalFiles": 1, "sourceExtractions": 0, "productSubstitutions": 0,
        "boundaries": [
            "MainWindow.rtl is an explicit test value port.",
            "Process-local NSSearchField.mouseDown and NSMenu.popup recorders capture dispatch only.",
            "Original native method implementations are restored before process exit.",
            "Native field editing and popup display intentionally do not execute.",
            "Actual NSEvent, NSSearchFieldCell geometry, NSMenu, NSView conversion and entire original DSF class execute.",
            "No foreground window, event posting, HID or autosaved recents; fixture uses no application defaults API.",
        ],
        "notClaimed": ["field-editor focus", "rendered UI", "App/native gate",
                       "engine/database", "persistence", "performance"],
        "inputsUnchanged": unchanged,
    }
    (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    result = {
        "phase": args.phase, "recorderCompileExit": native.returncode,
        "originalCompileExit": compiler_exit, "runtimeExit": runtime_exit,
        "wrapperExit": wrapper_exit, "caseCount": EXPECTED_CASES,
        "passed": passed, "failed": failed, "validationError": validation_error,
        "inputsUnchanged": unchanged, "manifestSHA256": sha((out / "INPUTS.json").read_bytes()),
        "finishedAt": datetime.now(timezone.utc).isoformat(),
    }
    (out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result))
    return wrapper_exit


if __name__ == "__main__":
    raise SystemExit(main())
