# MemTrim Rewrite 0.1.3 experimental

0.1.3 fixes first-round stop propagation using bounded post-release admission, without granting a new low-free budget. Read REVERSE-0.1.3.md for exact original exit rules and the explicitly different recovery policy. 0.1.2 device evidence confirms pressure work but only ONE actual deep round, not an interrupted second round. 0.1.3 remains untested on-device.

Independent implementation for authorized jailbroken iOS devices. Original third-party binaries are not linked or republished. 0.1.1 failed device acceptance: successful helper exit did not reproduce the original pressure/release behavior.

Three native Settings actions:
- normal: availability/worker-headroom planned 7MiB allocations, one held-and-release round.
- deep: 3MiB allocations, two held-and-release rounds.
- SB: acknowledged SpringBoard warning/URL/sqlite/allocator cache phase, bounded normal pressure worker, acknowledged final cache phase without a second warning.

The helper accepts exactly normal|deep|sb. It neither accepts arbitrary paths/code nor changes other PID limits. Self limit requests are bounded, queried and read back. There is no victim selection, kill-other-process, restart, exploit or protection bypass. System Jetsam may still occur as a consequence of pressure; save work first.

0.1.2 removes free-based preflight skip, WARN-immediate-stop and 6-second deadline. Free below8MiB enters a short bounded wait. Effective worker headroom remains a hard boundary; CRITICAL pressure stops safely. Soft pressure deadline45 seconds; SIGTERM/INT and parent change cancel; allocation addresses are released on every normal stop path. A 65-second outer signal timeout and 70-second fatal alarm backstop prevent a stalled helper from persisting.

Settings Cancel requests SIGTERM. In some jailbreak identity configurations a mobile caller may not be allowed to signal an already root-owned helper; an explicit fixed Darwin cancel notification is also registered by the helper while running. No arbitrary PID cancellation command is exposed. Layout uses automatic row sizing and constraints for portrait/landscape.

JSON reports outcomes executed/partial/no-work, stop reason, bytes touched and page writes, held-byte peak, measured task footprint/resident peaks, round details, worker limit errno/readback and before/after host/task snapshots. Exit0 is not proof of reclaim. Physical page writes and available free are different metrics; net release is not proven. SB acknowledgments mean handlers returned, not that caches reclaimed a promised byte count.

Read REVERSE-0.1.2.md for addresses, arithmetic, separate original/new behavior and evidence gaps. Read VALIDATION.md for test scope. Build on a real Mac with bash build-mac.sh; workflow uses macos-15 and Apple iPhoneOS SDK, arm64e target iOS15. Local Linux cross-compilation is an additional check, not the release build.

Packages: rootful, rootless-prefix /var/jb and RootHide conversion input. No package is installed by the build. RootHide conversion and jailbreak trust/permissions must be validated on the actual target. No lockscreen automatic feature or UI redesign is included.

Not device-validated: 0.1.2 reclaim efficacy, worker entitlements/limits, SB notify delivery, Jetsam timing, rotation and cancellation under the target jailbreak. Do not claim that an arm64e binary or valid ad-hoc signature proves runtime compatibility.
