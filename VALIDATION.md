# Validation 0.1.2 experimental

0.1.1: FAILED real-device acceptance per user. No confirmed single runtime cause; old code's free-based guard, WARN-immediate-stop, six-second deadline and absent self-limit setup differ materially from original.

Host tests: `cc -std=c11 -Wall -Wextra -Werror test-plan.c && ./a.out` checks 20480 bounded planning cases plus specific low-free/zero-headroom/OS-branch regressions. Local Apple-target cross-compilation runs with warnings-as-errors. Real Mac workflow runs the same host test, builds all four Mach-O components using Apple SDK, codesigns and verifies signatures, inspects headers and dependencies, then packages without installation.

No local pressure test is run against iOS or the host. Host arithmetic simulation is not proof of physical page commitment or reclaim. Runtime JSON explicitly reports page writes, held bytes, measured task footprint/resident peak, rounds, stop, snapshots and permission/readback errors separately. UI never equates exit0 with reclaimed bytes.

SB static chain is documented in REVERSE-0.1.2.md. New protocol waits initial handler acknowledgment before pressure, and a final handler acknowledgment after pressure. Acknowledgment is not a cryptographic/authenticated proof; local notify participants can spoof or cancel, but cannot inject arbitrary operations via the helper. Fixed cancel IPC can only stop this running helper. No other-PID modification, process killing, reboot/respring, unrelated repository, installation or source-feed changes are authorized or performed.

Remaining device checks: root/mobile setuid behavior, jailbreak trust/entitlements, SpringBoard injection/notify delivery, physical footprint measurement, cancellation, portrait/landscape UI, SB handler exceptions, Jetsam timing, active/inactive worker readback, actual reclaimed memory and net effect. Target build iOS15+ arm64e; RootHide input must be converted by the user's established tool. No claim of binary compatibility based solely on package naming.
