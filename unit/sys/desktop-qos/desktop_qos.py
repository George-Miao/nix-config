"""Place desktop jobs, never their terminal or the entire application scope."""

import errno
import os
import re
import select
import signal
import socket
import struct
import sys
import time
from collections import defaultdict
from contextlib import contextmanager
from dataclasses import dataclass
from itertools import batched
from json import loads
from pathlib import Path

import dbus


TICKS = os.sysconf("SC_CLK_TCK")
SLICES = {
    "gamescope": "session",
    "gamescope-game": "session",
    "game": "game",
    "build": "background",
    "auto": "background",
    "normal": "app",
}
GAMESCOPE = {"gamescope", "gamescope-wl"}
SHELLS = {"bash", "fish", "zsh", "sh"}
COMPILERS = {"rustc", "cc1", "cc1plus", "clang", "clang++", "ld.lld", "rust-lld", "ninja"}
PACKAGERS = {"npm", "pnpm", "bun", "yarn"}
STEAM_CLIENT = {"steam", "steamwebhelper", "steamservice"}
GONE = (FileNotFoundError, ProcessLookupError, PermissionError)


@dataclass(frozen=True, slots=True)
class Process:
    pid: int
    name: str
    parent: int
    group: int
    tty: int
    foreground: int
    cpu: float
    start: int
    scope: Path

    @classmethod
    def read(cls, pid, scope):
        # comm can contain spaces, parentheses and even newlines.
        # A capability-bearing Gamescope can have a root-owned stat file.
        # The PID directory still reports the effective UID.
        if os.stat(f"/proc/{pid}").st_uid != os.getuid():
            return None
        with open(f"/proc/{pid}/stat", "rb") as stat:
            head, _, tail = stat.read().rpartition(b") ")
        fields = tail.split()
        if fields[0] == b"Z":
            return None
        return cls(
            pid, os.fsdecode(head.partition(b"(")[2]), int(fields[1]),
            int(fields[2]), int(fields[4]), int(fields[5]),
            (int(fields[11]) + int(fields[12])) / TICKS, int(fields[19]), scope,
        )

    def argv(self):
        with open(f"/proc/{self.pid}/cmdline", "rb") as args:
            return os.fsdecode(args.read(4096)).rstrip("\0").split("\0")


def command(proc):
    name = proc.name
    if name == "reaper":
        args = proc.argv()
        if len(args) >= 3 and args[1] == "SteamLaunch" and re.fullmatch(r"AppId=[1-9][0-9]*", args[2]):
            return "game"
    if name in COMPILERS:
        return "build"
    if name in STEAM_CLIENT or name in {"rust-analyzer", "cargo-watch"}:
        return "interactive"
    if name == "cargo":
        args = proc.argv()[1:]
        subcommand = next((arg for arg in args if not arg.startswith(("+", "-"))), None)
        return "build" if subcommand in {"b", "build", "t", "test", "bench", "rustc"} else "interactive"
    if name in PACKAGERS or name in {"node", "MainThread"} or name.startswith("npm "):
        args = proc.argv()
        # Node 24 names its main thread MainThread. npm may replace argv entirely.
        if args[0].startswith("npm "):
            args = args[0].split()
        elif name == "MainThread" and os.path.basename(args[0]) != "node":
            return None
        elif name in {"node", "MainThread"} and len(args) > 1:
            args = args[1:]
        runner = Path(args[0]).name.split(".")[0].removesuffix("-cli")
        if runner in PACKAGERS and "--watch" not in args:
            if args[1:2] == ["build"] or args[1:3] in (["run", "build"], ["run-script", "build"]):
                return "build"
        return "interactive"
    return None


class Windows:
    """Follow changes in window ownership, not focus, titles or geometry."""

    def __init__(self):
        self.sock = None
        self.by_id = None
        self.partial = b""

    def connect(self, poll):
        if self.sock is not None:
            return
        for path in Path(os.environ["XDG_RUNTIME_DIR"]).glob("niri.*.sock"):
            sock = socket.socket(socket.AF_UNIX)
            try:
                sock.settimeout(0.25)
                sock.connect(str(path))
                sock.sendall(b'"EventStream"\n')
            except OSError:
                sock.close()
                continue
            self.sock = sock
            poll.register(sock, select.POLLIN)
            break

    def receive(self, poll):
        try:
            data = self.sock.recv(65536)
        except ConnectionError:
            data = b""
        if not data:
            poll.unregister(self.sock)
            self.sock.close()
            self.sock = self.by_id = None
            self.partial = b""
            return True

        lines = (self.partial + data).split(b"\n")
        self.partial = lines.pop()
        changed = False
        for line in lines:
            if not line.startswith(b'{"Window'):
                continue
            event = loads(line)
            if "WindowsChanged" in event:
                self.by_id = {}
                opened = event["WindowsChanged"]["windows"]
                changed = True
            elif "WindowOpenedOrChanged" in event:
                opened = [event["WindowOpenedOrChanged"]["window"]]
            elif "WindowClosed" in event:
                self.by_id.pop(event["WindowClosed"]["id"], None)
                changed = True
                continue
            else:
                continue
            for window in opened:
                owner = window["pid"], window["app_id"] or ""
                if self.by_id.get(window["id"]) != owner:
                    self.by_id[window["id"]] = owner
                    changed = True
        return changed

    def owners(self):
        if self.by_id is None:
            return None
        return {pid: app for pid, app in self.by_id.values() if pid}


class Activity:
    """Only infer intent for sustained, non-foreground shell jobs under contention."""

    def __init__(self):
        self.samples = {}

    def background(self, leader, now, active, pressure):
        key = (leader.pid, leader.start)
        before, cpu, since, last = self.samples.get(key, (now, leader.cpu, now, now))
        threshold = 0.1 if active else 0.6
        if pressure and leader.cpu - cpu >= threshold * (now - before):
            last = now
        else:
            since = now
        self.samples[key] = (now, leader.cpu, since, last)
        return now - last < 30 if active else now - since >= 8

    def classify(self, processes, inherited, owners, now, pressure):
        jobs = defaultdict(list)
        groups = defaultdict(list)
        protected = set()
        children = defaultdict(list)
        pending = []
        for proc in processes.values():
            if proc.parent in processes:
                children[proc.parent].append(proc)
            else:
                # A fork concurrent with a scope move can leave a child behind.
                pending.append((proc, inherited.get(proc.parent)))

        while pending:
            proc, role = pending.pop()
            scope = proc.scope.name
            if scope.startswith(("qos-game-", "qos-gamescope-game-")):
                role = role or ("game", proc.pid)
            elif not role or role[0] == "interactive":
                try:
                    kind = command(proc)
                except GONE:
                    continue
                app = owners.get(proc.pid) if owners else None
                game_window = (
                    app and proc.name not in STEAM_CLIENT
                    and proc.name not in {"Xwayland", "xwayland-satell"}
                    and re.fullmatch(r"steam_app_[1-9][0-9]*", app)
                )
                if kind == "game" or game_window:
                    role = ("game", proc.pid)
                elif not role and kind:
                    role = (kind, proc.pid)
            # Gamescope is a compositor, not a priority for its whole tree.
            # Remember the payload's slice for children forked after the move.
            pending.extend((child, role) for child in children.get(proc.pid, ()))
            if proc.name in GAMESCOPE:
                if not scope.startswith("qos-gamescope-"):
                    kind = "gamescope-game" if role and role[0] == "game" else "gamescope"
                    jobs[kind, proc.pid].append(proc)
            elif scope.startswith("qos-game-"):
                continue
            elif role and role[0] != "interactive":
                jobs[role].append(proc)
            elif scope.startswith("qos-gamescope-"):
                jobs["normal", proc.group].append(proc)
            else:
                groups[proc.group].append(proc)
                if role or (owners and proc.pid in owners):
                    protected.add(proc.group)

        for group, members in groups.items():
            scope = members[0].scope.name
            active = scope.startswith("qos-auto-")
            leader = processes.get(group)
            shell = processes.get(leader.parent) if leader else None
            if (
                (active or pressure) and owners is not None
                and group not in protected and leader and leader in members
                and leader.tty and leader.foreground > 0 and leader.foreground != group
                and (active or scope.startswith("app-qos-normal-") or (shell and shell.name in SHELLS))
            ):
                if self.background(leader, now, active, pressure):
                    if not active:
                        jobs["auto", group] = members
                    continue
            elif leader:
                self.samples.pop((leader.pid, leader.start), None)
            if active:
                jobs["normal", group] = members
        return jobs


def members(scope):
    try:
        return map(int, (scope / "cgroup.procs").read_bytes().split())
    except GONE:
        return ()


def pidfd(proc):
    # Pin the snapshot identity before asking systemd to migrate it. Never send
    # bare PIDs: build workers frequently disappear between sampling and dispatch.
    fd = os.pidfd_open(proc.pid)
    try:
        current = Process.read(proc.pid, proc.scope)
        if current and (current.start, current.name) == (proc.start, proc.name):
            group = Path(f"/proc/{proc.pid}/cgroup").read_text().strip()
            if group == f"0::/{proc.scope.relative_to('/sys/fs/cgroup')}":
                return dbus.types.UnixFd(fd)
    finally:
        os.close(fd)


def place(manager, kind, processes):
    # Keep each message within the session bus's Unix FD limit.
    for chunk in batched(processes, 16):
        fds = []
        for proc in chunk:
            try:
                fd = pidfd(proc)
                if fd is not None:
                    fds.append(fd)
            except GONE:
                continue
        if not fds:
            continue
        prefix = "app-qos" if kind == "normal" else "qos"
        name = f"{prefix}-{kind}-{chunk[0].pid}-{time.monotonic_ns()}.scope"
        try:
            manager.StartTransientUnit(name, "fail", [
                ("Slice", SLICES[kind] + ".slice"),
                ("CollectMode", "inactive-or-failed"),
                ("IOAccounting", True),
                ("PIDFDs", dbus.Array(fds, signature="h")),
            ], [])
        except dbus.DBusException as error:
            print(f"{name}: {error}")


def scan(root, activity, owners):
    inherited = {}
    games = list((root / (SLICES["game"] + ".slice")).glob("qos-game-*.scope"))
    for scope in (root / "background.slice").glob("qos-build-*.scope"):
        for pid in members(scope):
            inherited[pid] = ("build", pid)

    # A large process group can span multiple FD batches. Reconsider all its
    # members together, even when the group leader lives in another scope.
    automatic = list((root / "background.slice").glob("qos-auto-*.scope"))
    now = time.monotonic()
    pressure = float(Path("/proc/pressure/cpu").read_text().split()[1].split("=")[1]) >= 5
    live = set()
    # Visit game scopes first so late forks in the original application
    # scope can still be matched to their already-moved parent.
    scopes = [(scope,) for scope in games]
    scopes.extend((scope,) for scope in (root / "app.slice").glob("app-*.scope"))
    scopes.extend((scope,) for scope in (root / "session.slice").glob("qos-gamescope-*.scope"))
    if automatic:
        scopes.append(automatic)
    for cohort in scopes:
        processes = {}
        for scope in cohort:
            for pid in members(scope):
                if scope.name.startswith("qos-game-"):
                    inherited[pid] = ("game", pid)
                try:
                    proc = Process.read(pid, scope)
                except GONE:
                    continue
                if proc:
                    processes[pid] = proc
                    live.add((pid, proc.start))
        jobs = activity.classify(processes, inherited, owners, now, pressure or bool(games))
        for (kind, _), job in jobs.items():
            yield kind, job
    activity.samples = {key: value for key, value in activity.samples.items() if key in live}


# linux/connector.h and linux/cn_proc.h: nlmsghdr, cn_msg, proc_input.
NETLINK_CONNECTOR = 11
CN_IDX_PROC = CN_VAL_PROC = 1
PROC_EVENT_EXEC = 2
SUBSCRIBE = struct.Struct("=IHHII IIIIHH II")
EXEC_EVENT = struct.Struct("=36x I 16x I")  # proc_event.what and exec.process_tgid


@contextmanager
def launches():
    with socket.socket(socket.AF_NETLINK, socket.SOCK_DGRAM, NETLINK_CONNECTOR) as sock:
        sock.bind((0, CN_IDX_PROC))

        def subscribe(operation):
            sock.send(SUBSCRIBE.pack(
                SUBSCRIBE.size, 3, 0, 0, sock.getsockname()[0],  # NLMSG_DONE
                CN_IDX_PROC, CN_VAL_PROC, 0, 0, 8, 0,
                operation, PROC_EVENT_EXEC,
            ))

        subscribe(1)  # PROC_CN_MCAST_LISTEN
        try:
            yield sock
        finally:
            subscribe(2)  # PROC_CN_MCAST_IGNORE


def launched(sock, prefixes):
    try:
        packet, sender = sock.recvfrom(EXEC_EVENT.size)
    except OSError as error:
        if error.errno == errno.ENOBUFS:
            return True  # Reconcile from cgroups after a burst overflowed the queue.
        raise
    if not prefixes or sender[0] or len(packet) < EXEC_EVENT.size:
        return False
    event, pid = EXEC_EVENT.unpack(packet)
    if event != PROC_EVENT_EXEC:
        return False
    try:
        with open(f"/proc/{pid}/cgroup", "rb") as group:
            return group.readline().startswith(prefixes)
    except GONE:
        return False


def monitor(root):
    prefix = f"0::/{root.relative_to('/sys/fs/cgroup')}/".encode()
    prefixes = tuple(prefix + path for path in (
        b"app.slice/app-", b"game.slice/qos-game-", b"session.slice/qos-gamescope-",
        b"session.slice/niri.service",
    ))
    activity = Activity()
    windows = Windows()
    with launches() as events, open("/proc/pressure/cpu", "r+b", buffering=0) as cpu:
        # 5% stall in two seconds. /proc/pressure replaces the final byte with NUL.
        cpu.write(b"some 100000 2000000\n")
        poll = select.poll()
        poll.register(events, select.POLLIN)
        poll.register(cpu, select.POLLPRI)
        due = time.monotonic()
        while True:
            now = time.monotonic()
            if due is not None and now >= due:
                windows.connect(poll)
                moved = False
                for job in scan(root, activity, windows.owners()):
                    moved = True
                    yield job
                # Reconcile forks racing a move. Otherwise sample only while
                # evaluating a sustained load or waiting for it to cool down.
                earliest = now + 2
                due = earliest if moved or activity.samples else None

            timeout = None if due is None else max(0, int((due - time.monotonic()) * 1000) + 1)
            for fd, _ in poll.poll(timeout):
                if fd == events.fileno():
                    # While a scan is pending, drain without opening /proc.
                    changed = launched(events, prefixes if due is None else ())
                elif fd == cpu.fileno():
                    changed = True
                else:
                    changed = windows.receive(poll)
                if changed and due is None:
                    # Coalesce launch bursts and let wrappers finish exec.
                    due = max(earliest, time.monotonic() + 0.25)


def main():
    systemd = dbus.SessionBus().get_object("org.freedesktop.systemd1", "/org/freedesktop/systemd1")
    manager = dbus.Interface(systemd, "org.freedesktop.systemd1.Manager")
    group = systemd.Get("org.freedesktop.systemd1.Manager", "ControlGroup",
                        dbus_interface="org.freedesktop.DBus.Properties")
    root = Path("/sys/fs/cgroup" + group)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    for kind, job in monitor(root):
        place(manager, kind, job)


if __name__ == "__main__":
    main()
