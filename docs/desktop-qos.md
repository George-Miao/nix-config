# Desktop QoS on NixOS: Akan pilot

**Goal:** keep input, window switching, typing, audio and ordinary application launches responsive during builds and syncs. Let batch work use the entire idle machine where practical. The opt-in policy is configured for Akan only. The measurements below are the pre-policy baseline, not results.

## Choosing a priority while developing

Run `cargo check`, `npm run dev` and other commands you are waiting on normally. Use `bg-run cargo test --workspace` or `bg-run npm run build` for work you want to yield to the desktop. `bg-run` is synchronous: the job keeps your terminal, directory and environment, and returns its own exit status. Use the shell's `&` separately if you want the prompt back.

On Akan, `desktop-qos.service` sleeps until a process launches, niri reports a window change or the kernel signals CPU pressure. It batches events and checks at most once every two seconds. Timed checks continue during CPU sampling, priority recovery and briefly after moving a job. Short jobs can finish before a check.

Cargo builds and tests, compiler workers, Ninja and Node package builds move into `background.slice`. `cargo check`, language servers, plain Node processes and dev servers stay at normal priority. Only the job and its children move, not the shell, editor or other terminal tabs. Use `bg-run` for immediate placement or `systemd-run --user --scope --slice=app.slice --expand-environment=no -- COMMAND` to opt out. Existing services, explicit scopes and remote jobs are outside automatic classification.

For other jobs, the classifier only considers background terminal jobs launched by a shell, with no niri window. They must use at least 60% of a core for eight seconds while CPU pressure (`some avg10`) is at least 5% or a game is running. Bringing a job to the foreground (`fg`) or opening a window restores normal priority at the next sample. Otherwise it returns to normal after 30 seconds without contention or with CPU use below 10% of a core. This heuristic is disabled without niri.

Steam's `reaper SteamLaunch AppId=...` process and its game tree, including Proton, get `game.slice` even when unfocused. A `steam_app_<id>` window can also identify a game. The Steam client, downloads and web helpers do not get the boost. No launch options are needed. Scopes disappear when their last process exits. The kernel redistributes idle CPU time; these are not CPU caps, GPU settings or realtime priorities.

Gamescope itself runs in `session.slice`. The dedicated Gamescope login starts Steam separately in `app.slice`. When using `gamescope -- %command%` in Steam, the game stays in `game.slice`. Wrapping a regular desktop command in Gamescope does not give that command compositor priority.

Inspect `systemctl --user status desktop-qos.service`, `systemctl --user list-units 'qos-*.scope'` and `/proc/$PID/cgroup`. Stopping the classifier stops new moves; it does not kill or reschedule existing scopes.

## What the running machine tells us

| Observed on Akan | Consequence for the pilot |
|---|---|
| Unified cgroup v2; CPU, I/O and memory controllers available. Niri, PipeWire and WirePlumber already run in `session.slice`. Chromium has its own scope in `app.slice`. | Use systemd's existing desktop grouping. Keep PipeWire's RTKit configuration (`unit/sys/pipewire.nix`); do not give desktop apps realtime scheduling. |
| User slice defaults: `session.slice` 100, `app.slice` 100, `background.slice` 30 CPU weight. Syncthing is currently in `app.slice`. Zellij shares a Ghostty surface scope. | Moving the right processes matters more than raising every GUI application's priority. Do not demote an entire terminal just to demote a compiler. |
| 16 logical CPUs; client reports Nix `max-jobs = 16`, `cores = 0`, `use-cgroups = false`. `nix-daemon.service` lives in `system.slice`, `Nice=5` in `system/shared/nixos.nix`; no service CPU/I/O weight or memory high watermark. | Launching `nix build` in a low-priority terminal is insufficient: local multi-user builds are performed by the daemon. Check an actual build child, not just the CLI. |
| About 31 GiB RAM; zswap enabled over a 32 GiB Btrfs swapfile used for hibernation; swappiness 100. A sample had about 18 GiB available despite about 25 GiB of allocated swap. | Do not clear swap, replace the resume device with zram or infer active thrashing from swap usage. Check swap traffic and memory stalls. |
| One sample of 10-second PSI: I/O `full` 12.68%, memory `full` 0%, CPU `some` 0.27%. NVMe scheduler `none`; no entries in `io.cost.model` or `io.cost.qos`. | Storage stalls are a higher-priority investigation than CPU tuning alone. This sample does not identify the writer or prove SSD saturation. Do not assume setting `IOWeight` will change NVMe throughput. |
| `systemd-oomd` active; `oomctl` showed two Ghostty scopes monitored, not a general batch policy. | Avoid broad OOM policy on the user session: losing the terminal can also lose the live Zellij server. |

These are observations, not permanent settings. Baseline commands: `systemd-cgls`, `systemctl --user show session.slice app.slice background.slice -p CPUWeight`, `cat /proc/$PID/cgroup`, `nix config show`, `swapon --show`, `oomctl`, `cat /proc/pressure/{cpu,io,memory}`. Inspect a unit with `systemctl show UNIT -p ControlGroup`; prepend `/sys/fs/cgroup` to read its controller files. For user units add `--user`.

## 1. Place work before imposing limits

Akan sets `unit.desktop-qos.enabled = true;`. Other desktops, servers and Darwin keep their existing policy. No service needs a second launcher.

| Work | Placement | Initial CPU weight |
|---|---|---|
| Niri, Gamescope, Fcitx 5, session services, PipeWire | User `session.slice` | 200 |
| Steam game processes | User `game.slice` | 180 |
| Browser, editor, terminals, interactive language server and ordinary GUI services | User `app.slice` | 100 |
| Syncthing, Maestral, `bg-run` and automatically classified batch jobs | User `background.slice` | 30 |
| Nix daemon and its builders, Nix GC and optimisation, Btrfs scrub and SSD trim services | System `batch.slice` | 25 against root siblings `user.slice` and `system.slice` (normally 100 each) |
| Networking, login, secrets, system D-Bus, systemd itself | Existing system placements | Unchanged |

CPU weights are **relative among competing siblings**, not percentages of the laptop or core reservations. User `background.slice` and system `batch.slice` do not compete directly. A lone runnable class can use otherwise idle CPUs; parallelism limits below are a separate tradeoff. Do not cap `user.slice`, boost all of `system.slice`, change CPU affinity on hybrid cores or set `CPUQuota` on the compositor.

Switch **between builds**, since moving the Nix daemon may restart it. Log out and back in before testing the session if running services have not moved. Check `systemctl --user show syncthing.service maestral.service app-org.fcitx.Fcitx5@autostart.service -p Id -p Slice`, `systemctl show nix-daemon.service -p ControlGroup -p Nice` and `/proc/<builder-pid>/cgroup` during a build.

After activation, Akan's `rb` asks the daemon to build, leaving the switch itself outside the batch group. Other privileged commands can bypass the daemon through direct store access. Use `sudo NIX_REMOTE=daemon nix build ...` when a privileged build is necessary. A user scope around a client does not move existing daemons, Docker containers or Waydroid payloads.

## 2. Control Nix fan-out

Akan sets `nix.settings.max-jobs = 2;` and leaves `cores` at the NixOS default of `0`. Each of the two concurrent builds can use all available cores. They share the same low-priority slice and can oversubscribe the CPU. Interactive `nix develop` requests may queue behind long daemon jobs.

If simultaneous heavy link steps cause reclaim or long stalls, try `max-jobs = 1` before imposing memory limits. Compare wall time and UI latency on the **same uncached work**; do not compare a rebuild with a cache hit.

`max-jobs` is a scheduling setting, not a host-wide semaphore across all independent Nix invocations. Check the aggregate under concurrent clients.

## 3. Treat disk, memory and other bottlenecks separately

Use `systemd-cgtop --depth=6 -i` for per-group traffic, `iostat -xz 1` for device queues and `pidstat -d 1` for processes. Compare with `vmstat 1` and `pw-top`. I/O accounting does not throttle or record a history. No collection service is needed.

Akan has **no disk cap or memory threshold by default**. Test one change at a time on the identified producer. For example, `systemd.slices.batch.sliceConfig.MemoryHigh = "16G";` tests a soft batch budget. Use `systemd.services.nix-gc.serviceConfig.IOWriteBandwidthMax` for a measured GC write bottleneck, not for traffic from unrelated services. For a user job, `systemd-run --user --scope --slice=background.slice --expand-environment=no -p MemoryHigh=4G -- COMMAND` confines a trial to one command tree. These example sizes are not universal settings.

**Disk.** First attribute I/O using per-cgroup `io.stat` deltas, per-cgroup `io.pressure`, device latency/queue depth (`iostat -xz 1` if available), and changes in `pswpin`/`pswpout` in `/proc/vmstat`. Check `lsblk` for the backing device and correlate with the foreground stall. Compare compile, link, sync and GC phases. Keep existing scheduled optimisation off-hours and run bulk copies/backup/GC outside interactive periods where practical. Timers can catch up after boot; audit the *service* they launch. Btrfs supports cgroup writeback but shared inodes, filesystem metadata and swap I/O complicate attribution.

On the current `none` scheduler, an `io.weight` file is not proof of proportional service. Do not switch the whole SSD to a new scheduler or enable iocost with guessed model coefficients. If one measured writer still blocks the UI, trial `IOWriteBandwidthMax` **on that producer**, on the verified backing device. Start around half of its observed sustained write rate during the failing workload, not half the SSD marketing speed. Use `IOWriteIOPSMax` instead if small random writes dominate; only limit reads if reads are the demonstrated cause. Inspect the resulting `io.max` and verify actual throughput and foreground latency. These are hard ceilings even when the machine is idle. Remove an ineffective cap. Do not cap the root filesystem globally or throttle swap to hide memory pressure.

**Memory.** Keep swap, zswap, resume and swappiness unchanged in the first trial. Record `memory.current`, `memory.stat`, `memory.events` and `memory.pressure` per class, including `high`, `oom` and `oom_kill` deltas. If batch growth precedes reclaim stalls after reducing fan-out, trial `MemoryHigh=16G` on system `batch.slice` on this machine only. This is a reclaim/throttling threshold, not a reservation or hard limit. Raise it or reduce concurrency if repeated reclaim worsens storage stalls. Do not apply it to desktop apps or the entire user manager. Consider a separate threshold for an identified user batch service only if the evidence points there.

Do not add `MemoryMax`, `MemoryMin`, `MemorySwapMax=0` or another OOM daemon in the first rollout. If critical session processes are being reclaimed under repeatable pressure, trial a small `MemoryLow` based on their measured working set and provision effective protection through the ancestor hierarchy; check sibling overcommit. If batch jobs can exhaust the machine despite throttling, put *restartable jobs* in separate disposable units before considering a hard limit or `ManagedOOMMemoryPressure=kill` on a monitored parent. `systemd-oomd` selects eligible descendant cgroups, not arbitrary individual bad PIDs. Never treat the whole login session or the multi-client Nix daemon as a disposable job. Test victim selection on disposable units, not active editor or terminal sessions.

**Audio, GPU, power and networking.** Preserve RTKit; compare PipeWire xrun **deltas** in `pw-top`. CPU and disk weights cannot fix GPU queue contention, firmware `PROCHOT`, or a saturated uplink. For GPU-heavy background work, first reduce the application's GPU concurrency or run it later. If SSH or calls lag only during sync/upload, trial a Syncthing upload limit below measured uplink capacity before changing network queueing globally. Check CPU frequencies and thermal/throttle status under load on battery and AC; do not override hardware protection to make a benchmark pass.

## 4. Prove it, then roll it out

1. **Baseline without changes.** On the same power source, power profile, display refresh and thermal state, collect idle and loaded samples. Record a reproducible UI action (e.g. time from invoking an existing editor window to its first visible update; for true input latency, film keypress and display together). Use compositor presentation timestamps if available for frame gaps. Do not substitute average CPU utilization or a shell command's runtime for UI latency.
2. **Test one interference source at a time.** Use a representative local build, a known restartable memory-heavy link, and a sync of disposable files; then test the usual combination. Keep an audio stream running. Record UI p95 latency, visible stalls, audio xruns, batch elapsed time, and PSI plus cgroup counter deltas over the same interval. Use repeated identical actions (at least 30 per run) and repeat runs. Stop if input becomes unusable, memory events indicate OOM, temperatures throttle, or production data is at risk. No swap clearing, cache dropping or deliberate global OOM.
3. **Initial acceptance criteria, not measured results:** under normal background load, p95 input-to-visible response below 100 ms and within 2× idle baseline; no repeatable freezes over 250 ms; zero new audio xruns during the trial; no OOM kills or broken interactive services. Aim for idle batch elapsed time no more than 20% worse than baseline; if missed, relax concurrency before abandoning classification. Investigate high PSI only where it coincides with a user-visible regression.
4. **Stage changes separately:** workload placement and CPU weights; Nix parallelism; then **only if indicated** a per-writer disk cap or batch memory threshold. Repeat the baseline workload after each stage. Confirm membership, actual `cpu.weight`, `io.max` and `memory.high` at the kernel, not just generated unit text. Confirm background jobs still finish. Verify once on battery and AC, and check normal resume with the existing hibernation setup during a planned maintenance window.
5. **Rollout and rollback.** Prototype supported properties with `systemctl [--user] set-property --runtime UNIT ...` on the correct manager, or disposable scopes; never experiment on the whole machine's root slice. Capture old values. Runtime overrides may outlive a service restart: restore the recorded values or clear the specific runtime drop-in before comparing declarative settings. Format/evaluate the proposed module, inspect generated units and build Akan before an intentional switch. Remove the opt-in import or return to the previous known-good generation if latency, login, audio or build reliability regresses. Do not deploy fleet-wide on the strength of a single laptop result.

## Primary references

- [systemd resource control](https://www.freedesktop.org/software/systemd/man/latest/systemd.resource-control.html): sibling weights, memory protection, throttling and device limits.
- [systemd special user slices](https://www.freedesktop.org/software/systemd/man/latest/systemd.special.html) and [transient scopes](https://www.freedesktop.org/software/systemd/man/latest/systemd-run.html): user-session placement and explicit job launch.
- [Linux cgroup v2](https://docs.kernel.org/admin-guide/cgroup-v2.html) and [pressure stall information](https://docs.kernel.org/accounting/psi.html): hierarchical controllers, writeback attribution, I/O cost and stall metrics.
- [Nix configuration settings](https://nix.dev/manual/nix/stable/command-ref/conf-file.html): `max-jobs`, `cores`, `use-cgroups`.
- [systemd-oomd](https://www.freedesktop.org/software/systemd/man/latest/systemd-oomd.service.html) and [Linux zswap](https://docs.kernel.org/admin-guide/mm/zswap.html): scope of pressure-based killing and compressed swap caching.
