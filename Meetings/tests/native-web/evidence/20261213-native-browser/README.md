# Actual Swift SDK and browser acceptance

The accepted run used source candidate `974d120cfe531b16fdc9cf53964a3fe78fa59a2f`, native source compiled at `6c7dcdd`, and unchanged web executable inputs built at `c5ee7c5` (build `w7DvnGWtoDp0cUCwnd5kQ`). The runner verified 29 web input hashes and every compiled native source against the candidate.

Seven actual browser scenarios passed, with zero page errors. The single matching native XCTest executed and passed in 8.331 seconds; the bounded wrapper completed in 23.233 seconds. Camera and microphone remained off.

The scenarios cover late join with the exact already-present StudyAnchor.swift source file and zero content transfers; actual chosen-source RPC; selection/follow opt-out/return; presenter transfer and consent; durable chat/reply/source card/edit; share deletion while private reading and call survive; and host end clearing both adapters and disconnecting RTC. The fixture file SHA256 is `6197935028c8e0e3bb4d02689f6feecf91715505db67e7f795d5b3c93d025d1a`.

This is protocol and SDK integration acceptance on macOS with an actual browser. It is not the full Otzaria application, original Torah reader UI, physical iPad/iPhone, public Internet/TURN, production identity, or public TLS acceptance. The browser used a self-signed loopback TLS fixture; the native SDK used the same private SFU through its loopback WebSocket listener. LiveKit Server 1.13.11 and the pinned Swift SDK were unchanged.

The first attempt was correctly rejected before browser/native setup because its fixture configured ws instead of the broker-required wss URL. The production guard was preserved; only the fixture was corrected using the existing loopback TLS relay. The failed receipt and redacted diagnostic remain beside the accepted run.

All owned services exited and all six fixture ports were released. A later independent check found no process using the dedicated browser executable path. No shared/public service changed.

The source and chat screenshots were visually inspected. They show actual shared source and native/browser message exchange; they also exposed low-contrast camera-off participant metadata, which remains a separate downstream UI correction. These screenshots are evidence, not a claim that the native SwiftUI panel rendered.
