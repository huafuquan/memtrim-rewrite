# MemTrim Rewrite — experimental independent implementation

This repository contains new source, not the original MemTrim binaries. It is not endorsed by the original author. iOS 15–17 jailbreak test candidate, version 0.1.1. PreferenceLoader adds Settings > MemTrim with 内存优化 / 深度优化 / SB 优化. No installation was performed. Lock-screen automation and large-scale UI styling remain deferred. Read SECURITY.md for the narrowly scoped setuid helper boundary and outstanding RootHide device acceptance gates. This is a functional implementation candidate, not a claim of device-verified usability.

## Manual entry points (root shell on an authorized jailbroken device)

```
memtrim-rewrite normal
memtrim-rewrite deep
memtrim-rewrite sb
```

normal/deep execute bounded physical-page allocation/release in this short-lived process. Normal: 7 MiB blocks, one round, maximum 192 MiB. Deep: 3 MiB blocks, two rounds, maximum 384 MiB. Both also cap allocations at 25% of initially free pages, reserve 256 MiB of free pages, observe kernel memory-pressure notifications, and stop allocations after six seconds. No memorystatus limit elevation is performed. No processes are selected or killed. Return 0 means allocation/release was attempted, NOT a guaranteed system-memory improvement. The OS may still jetsam applications during pressure: a conservative cap is not a guarantee of safety. Do not use during unsaved work.

SB sends a dedicated Darwin notification, handled only inside SpringBoard: memory-warning notification, NSURLCache removal, optional sqlite3_release_memory(INT_MAX), malloc_zone_pressure_relief(NULL,0). The CLI waits up to ten seconds for acknowledgement; it does not report an unhandled notification as success. It currently implements the process-local cache-relief component, NOT the original daemon-assisted SB-pressure stage. This omission is explicit. Acknowledgement proves the handler reached its end, not positive reclaimed bytes. The notification channel is not a security boundary; do not use with untrusted local processes.

Output: normal/deep report free-page snapshots, peak bytes committed, and stop reason. Free pages are NOT total available memory. SB reports acknowledgement/status. Exit codes: 2 unavailable, 3 skipped/no allocation, 4 SB timeout, 64 usage, 75 lock unavailable/busy, 77 root required. All allocations are freed on normal completion. An advisory root-only lock prevents concurrent CLI operations; no daemon or timers are installed.

## Original binary static evidence

Input: com.crctdd.memtrim_0.1.3_iphoneos-arm64e.deb. Original package label iphoneos-arm64e is not evidence that every slice is arm64e: memtrimd and dylibs include arm64 and arm64e. Install names include @loader_path/.jbroot, libroothide references, and jbroot NSString helper calls: the original is RootHide-aware rather than a standard /var/jb rootless package.

The Swift preference bundle and client URL router both map memory/deep/clean-sb to com.crctdd.memtrim.request.normal / .deep / .sb. Preferences disassembly mapping addresses: 0x960c, 0x9660, 0x96b0. Client arm64 mapping: 0x5230, 0x5284, 0x52d4. MemTrimClient is URL bridging, not the pressure algorithm. Those are Darwin notify IPC requests, not an XPC call.

memtrimd registers notify dispatch handlers (main 0x1000041fc and 0x100004240). A request handler at 0x1000049d0 reads mode, checks enabled/busy state, sets state, and posix_spawn's the same executable with --worker plus mode (0x100004a60–0x100004aa0). Failure branches set a failure phase or forward a request notification. A watchdog and child-reaping path use kill: this must not be described as background-app killing without proving the target PID. The observed PID is the spawned worker. No respring was run or substituted.

Worker resolves memorystatus_control with dlsym at 0x1000046dc; calls MTDesiredWorkerLimit and MTPrepareWorkerLimit (0x100004700–714). MTPrepareWorkerLimit gets command 8 properties and sets command 7 properties with a 16-byte buffer (0x100007060–104). It is preparing its OWN process limit (getpid at 0x1000046f0), not reclaiming arbitrary victims. Desired limit is min(physicalRAM*78%+192MiB,physicalRAM*85%) for iOS <=16; for >16 the 78 becomes 60. Buffer details, privilege behavior, and exact platform compatibility require device calibration.

MTMakePlan 0x100005fb4 chooses 0x700000/one round for mode zero, 0x300000/two rounds otherwise. Further plan calculations involve physical RAM, free-memory snapshot, task footprint and worker limit; a reserve of 0x4000000 is visible. MTRun 0x10000615c executes the plan, allocation boundary and round-peak stop handling, low-free wait and adaptive callbacks. Worker allocator callbacks at 0x100005774/77c/788 call malloc/bzero/free. This proves staged memory pressure, not a magic purge system call. Dispatch memory-pressure source and kqueue are present, as are task_info and host VM statistics. The rewrite uses the verified block-size/round distinction but does NOT reproduce the entire adaptive controller, private limit adjustments, all model exceptions, or progress protocol.

Worker completion 0x1000052ac–3a0 distinguishes successful/stop/error outcomes; packed notify state is written and com.crctdd.memtrim.optimization.finished is posted only on a successful flag. Thus a notification send alone is not proof of actual completion.

SB is handled in MemTrimToast (SpringBoard-only filter), not in MemTrimClient. At arm64 0x4364 it calls the local cleanup function with true. 0x5024–5100: UIApplicationDidReceiveMemoryWarningNotification conditionally posted to NSNotificationCenter with UIApplication, sharedURLCache/removeAllCachedResponses, optional sqlite3_release_memory(INT_MAX), malloc_zone_pressure_relief(NULL,0). 0x4388 then posts a further notification; the literal table contains request.sb-pressure and sb.pressure-done. This is a multi-stage protocol, not merely malloc relief. The exact subsequent pressure plan and progress phase transitions remain unported. The rewrite intentionally exposes the real supported local cleanup, and is not labelled equivalent to full original SB optimization.

## Build and package

`bash build-mac.sh` builds with genuine Apple Xcode clang on macOS, signs ad hoc, verifies signatures, prints Mach-O headers/dependencies, and packages only new binaries with SpringBoard-only filter. package.py rejects non-arm64e output rather than modifying CPU headers. No maintainer scripts, install/respring/reboot actions, network telemetry or original binary dependencies. PreferenceLoader is now a declared dependency. The package includes a native PSViewController-based bundle, entry plist, Info.plist and deterministic 29/58/87px PNG resources; buttons disable during work and display actual worker output/exit status. A fixed-three-operation 4755 helper (not a shell, no arbitrary exec) permits mobile to invoke bounded root work and returns 77 if elevation fails; see SECURITY.md. All four Mach-O outputs are signature/subtype checked. Relative Library/usr layout matches a RootHide-style payload, but device-specific RootHide conversion, trust registration, PAC ABI acceptance, and injection are untested. This is not a standard rootless /var/jb package and not a TrollStore app. Original MemTrim should not be used concurrently while evaluating any pressure utility.

`sh build-local.sh` is a Linux compile/link probe only. In this environment LLVM LLD labels even arm64e-target links ARM64 ALL; these outputs MUST NOT be packaged as genuine arm64e. The cloud Apple build is the deliverable route.

No runtime results or reclaimed-memory benchmark is claimed. Build success, valid signatures and tar verification cannot establish runtime stability or memory gains. Recommended future authorized test: idle device, save all work, capture free pages/task footprint before/after each command, observe pressure/jetsam and SpringBoard crash logs, compare repeated runs and idle controls; SB absent-injection must timeout rather than report success.
