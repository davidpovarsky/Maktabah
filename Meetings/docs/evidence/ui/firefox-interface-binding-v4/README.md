# Original LiveKit RTC interface comparison

The exact LiveKit1.14.0 binary build-info matches the pinned sources in source-investigation.json. An explicit node_ip installs host address rewrite rules even with use_external_ip=false. The UDP mux separately binds allowed local interfaces. Rewriting several IPv4 interface sockets to one advertised loopback address can therefore create an advertised-address/socket mismatch. This is a concrete hypothesis, not proof of the observed Firefox failure.

The finite runner can now select one measured active private interface with --rtc-interface ens4. It sets the original rtc.node_ip to that interface's unique global-scope private IPv4 and rtc.interfaces.includes to the exact interface. HTTP bind remains loopback. This is interface filtering, not a promise to exclude supported IPv6 addresses. The original mDNS comparison remains enabled separately.

The original issuer, canonical database, quota16/86400, sealed build410485,39 source inputs, browser profile and all seven gates are unchanged. There is no firewall, public proxy, browser permission or production configuration change. --rtc-debug only writes original LiveKit/Pion logs to the private runtime directory; raw logs and exact interface addresses are not published.

Four read-only binding checks passed on the recorded pre-logging source: actual private interface, unchanged default, rejection of loopback, rejection of an invalid interface name. The reviewed successor only adds diagnostic logging. Final metadata-only changes project private node IP into an address class and record the binary SHA. The preflight projection is explicit and binds the unmodified private raw receipt by hash. No live acceptance has yet been inferred from these checks.

Avigail independently verified the pinned original interface filter, YAML schema and unchanged gates before the single coordinated comparison.
