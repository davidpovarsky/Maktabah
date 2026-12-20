# Isolated build 7 acceptance

Use development-server, directory /mnt/development/projects/meet-pnm-private-dec20 as d_povarsky. The preserved setup follows Meetings/deploy/pnm/README.md, with the prebuilt Next app and server in ../meet-pnm-build7-dec20/Meetings, PNM assets linked from ../meet-b-20261220/rights/dist, nginx snippet and upload guard in rights7. No public exposure or shared-service edits.

Before launch check the existing pid and owner, snapshots, pinned input digests in rights7/inputs.sha256, certificate lifetime, Next build exit and privacy of this directory. Never run another owner. Preserve the canonical database, keys and previous evidence. Do not relaunch expired certificates or run the launcher outside the namespace.

    sha256sum -c rights7/inputs.sha256
    openssl x509 -in cert.pem -noout -checkend 3000
    sudo -n unshare -n bash -c 'ip link set lo up; exec runuser -u d_povarsky -- python3 rights7/restart.py'

Wait for READY. The controller starts the loopback-only processes, verifies trusted localhost HTTPS and both blocked PNM chat uploads, and runs for up to 40 minutes. For an additional private host and participant use ./enter python3 rights7/fixtures.py N with one unused ticket number 0–3. Reserve 0 for the board QA agent and 1 for the file QA agent. A ticket may expire after 15 minutes. Use unique new output filenames across runs. Never send a ticket or grant in logs. The browser must use the same network namespace through ./enter, matching HTTPS origin https://localhost:18496, and the original login or session-cookie flow. Do not start additional browser sessions during high memory pressure. Private Mac SSH forwards can use run-specific rtc.sock, ice.sock and state.sock. Remove the forwards after testing.

To stop early, verify /proc/$(cat pid)/cwd points at this directory, process owner is d_povarsky, and command is exactly python3 rights7/restart.py. Then send TERM to that verified controller PID only. Confirm child exit, database shutdown log and no namespace listeners before reopening. On failure retain logs by run ID. The previous deploy snapshot is still present. For rollback, reselect the earlier Next workspace, matching PNM dist, matching nginx and backend, and keep the new namespace stopped. Never run the prior and current controller together.

## Recreate the pinned launcher inputs

The verified launcher for run-2669057 is rights7/restart.py. The earlier restart_private.py is retained for historical rollback only and points at a different Next build. After shutdown, restore into an empty rights7 directory under the existing private fixture. Preserve previously issued session files outside the replacement directory. Do not overwrite credentials or run a second controller.

```sh
source_root=/mnt/development/projects/meet-pnm-runtime-dec20/Meetings
test ! -e rights7 || exit 1
umask 077
mkdir -p rights7/www
cp "$source_root"/deploy/pnm/rights7/{restart.py,nginx.conf,serve.py,fixtures.py,inputs.sha256} rights7/
cp "$source_root"/deploy/pnm/pnm-upload-policy.cjs rights7/
git -C "$source_root" show ca991bfd42:Meetings/adapters/pnm/staging.nginx.conf > rights7/staging.nginx.conf
ln -s ../../../meet-b-20261220/rights/dist rights7/www/pnm
sha256sum -c rights7/inputs.sha256
```

This requires the retained per-run database, server settings and TLS pair, local ice.py and enter helper, verified client checkout with locked node_modules, exact built Next artifact and original server binaries. A clean rebuild produces new digests and requires its own acceptance. Never add the generated tickets, grants, room database, private config or TLS keys to Git. The accompanying guard for both finalization endpoints is mandatory for this isolated candidate. If it fails, preserve the prior fixture and stop this candidate. The earlier slot is not approved for production.
