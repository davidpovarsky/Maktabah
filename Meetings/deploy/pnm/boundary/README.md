# Canonical ingress checks, isolated sibling

Run 2700132 used a separate loopback-only network namespace under /mnt/development/projects/meet-pnm-boundary-private on development-server. No data or service was shared with the running build 7 test. The staged LiveKit executable, PNM binaries, SDK dependencies and original client distribution were reused from protected local assets. The sibling has its own TLS pair, private keys, database and logs. Never expose its internal ports.

Use the server, adapters/pnm/staging.nginx.conf, adapters/pnm/native-rtc.nginx.conf and this launcher together. The previous rights7 launch is historical. Its broker lacks the new auth subrequests. The two nginx configs are not interchangeable.

## Reopening the retained fixture

1. Verify the previous owner has finished, room database and service snapshots are intact, and cert.pem has enough lifetime. Use the existing non-root developer account and a mode 0700 private directory. Python requires PyJWT and PyYAML (tested with PyJWT 2.7.0). Never reuse fixture secrets outside this namespace.
2. Check the protected directory against this revision. Its rights7 folder uses the three files in this directory, both nginx snippets, deploy/pnm/pnm-upload-policy.cjs and the original fixtures.py. The launcher expects meet-pnm-boundary-dec20/Meetings/server as the sibling source root. Preserve the test inputs. The restart version omits the first-boot SQL import and applies 0600 to new tickets. Do not import the SQL dump into an existing database.
3. Build 7 Next KbrCkfTD9306jucNVBCWe is served in standalone mode. The web folder contains the standalone tree including the matching .next/static under web/apps/meetings. The original node_modules tree was unavailable. rights7/www/pnm links to meet-b-20261220/sync/dist at 09716b3814, index digest b5c0c0be01ee8f108b862e336a20dca78110ef931bbf788fd359508e736de942. The upload guard uses the locked rights dependencies.
4. Start only after the owner and pending tests have released their slot.

```sh
cd /mnt/development/projects/meet-pnm-boundary-private
sudo -n unshare -n bash -c 'ip link set lo up; exec runuser -u d_povarsky -- python3 rights7/restart.py'
```

After READY use ./enter for the browser and broker. The private Mac bridge forwards only the run-specific rtc.sock, ice.sock and state.sock. Keep those socket paths and credentials private. Manually terminate only the verified supervisor (owner, cwd, command, pid and namespace) with TERM, or let it close after 40 minutes. Verify database shutdown, listeners and forwards. The prior namespace remains independent.

## Evidence and limits

The signed fixture tests cover removal across restart, stale/renewed credentials, ambiguous input, role, identity and issuer checks. The isolated check_runtime_gateway.py uses a real nginx and broker with synthetic downstream services. On this separate real PNM/LiveKit stack, Chromium reached two connected peers. Host removal returned 200, guest LiveKit and NATS closed, guest chat returned 401, token verification returned 403, and the host remained connected. A different signed guest passed PNM verification, default chat uploads were denied on both finalization endpoints, then after leave its original RTC token was denied on an HTTP request to the Swift signaling ingress, and both PNM verification and externalDisplayLink returned 403. Private evidence is in revoke.log and run-2700132.

This is an ingress check, not independent revocation within LiveKit. Direct routes around the gateway must remain unreachable. Production issuer, tenant and consent binding, all-route enforcement, long-session renewal, graceful treatment of moderation failures, expired membership on direct connected peers and the independent PNM moderation API still require owner integration. The PNM HTTP gate validates sender and room, but upstream host actions do not themselves commit canonical moderation. Board, chat, notes and native device results require separate tests.
