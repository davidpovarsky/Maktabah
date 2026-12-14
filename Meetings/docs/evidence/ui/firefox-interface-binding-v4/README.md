# Original LiveKit RTC interface comparison

The exact LiveKit1.14.0 binary build-info matches the pinned sources in source-investigation.json. An explicit node_ip installs host address rewrite rules even with use_external_ip=false. The UDP mux separately binds allowed local interfaces. Rewriting several IPv4 interface sockets to one advertised loopback address can therefore create an advertised-address/socket mismatch. This is a concrete hypothesis, not proof of the observed Firefox failure.

The finite runner can now select one measured active private interface with --rtc-interface ens4. It sets the original rtc.node_ip to that interface's unique global-scope private IPv4 and rtc.interfaces.includes to the exact interface. HTTP bind remains loopback. This is interface filtering, not a promise to exclude supported IPv6 addresses. The original mDNS comparison remains enabled separately.

The original issuer, canonical database, quota16/86400, sealed build410485,39 source inputs, browser profile and all seven gates are unchanged. There is no firewall, public proxy, browser permission or production configuration change. --rtc-debug only writes original LiveKit/Pion logs to the private runtime directory; raw logs and exact interface addresses are not published.

Four read-only binding checks passed on the recorded pre-logging source: actual private interface, unchanged default, rejection of loopback, rejection of an invalid interface name. The reviewed successor only adds diagnostic logging. Final metadata-only changes project private node IP into an address class and record the binary SHA. The preflight projection is explicit and binds the unmodified private raw receipt by hash. No live acceptance has yet been inferred from these checks.

Avigail independently verified the pinned original interface filter, YAML schema and unchanged gates before the single coordinated comparison.


## Observed result: original seven-gate room acceptance passed

The single coordinated comparison, job_2b4c06110066, ran from 01:35:20.785 to 01:36:02.635 UTC and passed all seven original gates in 41.85 seconds. Both synthetic clients had native RTC and ICE connected; device requests were zero for both. The canonical room ended, both browser contexts and browser closed, and all owned process groups were absent. Source39 and the sealed candidate were verified unchanged.

The unchanged raw runner/browser receipts and six screenshots are committed beside this summary. Avigail independently checked the gates, source inputs, process return and JSON privacy. This is acceptance of the original build410485 under the measured private-interface fixture, not a build of the new SourceReader/ChatPanel source, public deployment, network isolation or Apple/iOS acceptance.

Six console errors classified only as host/other occurred near the cleanup/end window. Their exact meaning is not established; pageErrors is empty and all original gates passed. The evidence is not described as error-free. Raw debug logs remain private and untracked.

The historical driver environment label isolated-loopback is retained in the raw receipt. The runner records the actual interface class and explicitly makes no network isolation claim. The raw receipts are not rewritten.
