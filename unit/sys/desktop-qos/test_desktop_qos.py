import select
import socket
import unittest
from dataclasses import dataclass, replace
from pathlib import Path

from desktop_qos import Activity, Process, Windows


@dataclass(frozen=True)
class Sample(Process):
    args: tuple[str, ...]

    def argv(self):
        return list(self.args)


def task(pid, name, *args, parent=1):
    return Sample(pid, name, parent, pid, 1, 1, 0, 100, Path("app-terminal.scope"), (name, *args))


class WindowEvents(unittest.TestCase):
    def test_split_events_focus_and_disconnect(self):
        windows = Windows()
        poll = select.poll()
        stream, reader = socket.socketpair()
        with stream, reader:
            windows.sock = reader
            poll.register(reader, select.POLLIN)
            stream.sendall(b'{"WindowsChanged":{"windows":[{"id":1,"pid":40,"app_id":"editor"}]}}\n'
                           b'{"WindowOpenedOrChanged":{"window":{"id":2,')
            self.assertTrue(windows.receive(poll))
            self.assertEqual(windows.owners(), {40: "editor"})
            stream.sendall(b'"pid":42,"app_id":"steam_app_730"}}}\n')
            self.assertTrue(windows.receive(poll))
            self.assertEqual(windows.owners(), {40: "editor", 42: "steam_app_730"})
            stream.sendall(b'{"WindowFocusChanged":{"id":1}}\n')
            self.assertFalse(windows.receive(poll))
            stream.sendall(b'{"WindowClosed":{"id":1}}\n')
            self.assertTrue(windows.receive(poll))
            self.assertEqual(windows.owners(), {42: "steam_app_730"})
            stream.shutdown(socket.SHUT_WR)
            self.assertTrue(windows.receive(poll))
            self.assertIsNone(windows.owners())


class Classification(unittest.TestCase):
    def setUp(self):
        self.activity = Activity()
        self.shell = task(1, "zsh", parent=0)

    def moves(self, *tasks, windows=(), now=0, pressure=True, inherited=()):
        jobs = self.activity.classify(
            {task.pid: task for task in tasks}, dict(inherited),
            None if windows is None else dict(windows), now, pressure,
        )
        return {p.pid: kind for (kind, _), group in jobs.items() for p in group}

    def test_build_does_not_take_its_terminal_or_adjacent_check(self):
        tasks = [
            task(3, "rustc", parent=2), task(2, "cargo", "+stable", "build"),
            self.shell, task(4, "cargo", "check"), task(5, "rustc", parent=4),
            task(6, "rust-analyzer"), task(7, "rustc", parent=6),
            task(8, "cargo", "test"), task(9, "ninja"), task(10, "rustc"),
        ]
        self.assertEqual(self.moves(*tasks), {2: "build", 3: "build", 8: "build", 9: "build", 10: "build"})

    def test_node_build_not_development_server_or_watcher(self):
        tasks = [
            task(2, "node", "/bin/npm-cli.js", "run", "build"), task(3, "npm run build"),
            task(4, "npm", "run", "dev"), task(5, "node", "dev.js"),
            task(6, "pnpm", "run", "build", "--watch"), task(7, "bun", "run", "build"),
            replace(task(8, "node", "server.js"), name="MainThread"),
            replace(task(9, "/bin/node", "pnpm.cjs", "run", "build"), name="MainThread"),
        ]
        for now in (0, 10):
            self.assertEqual(self.moves(self.shell, *(replace(t, cpu=now) for t in tasks), now=now),
                             {2: "build", 3: "build", 7: "build", 9: "build"})

    def test_games_without_client_downloads_or_shared_x_server(self):
        tasks = [
            task(2, "steam"), task(3, "steamwebhelper", parent=2),
            task(4, "reaper", "SteamLaunch", "AppId=730", "--", parent=2),
            task(5, "proton", parent=4), task(6, "game.exe", parent=5),
            task(7, "reaper", "SteamLaunch", "AppId=0", parent=2),
            task(8, "steamservice", parent=2), task(9, "Xwayland"), task(10, "native"),
        ]
        self.assertEqual(self.moves(*tasks, windows=None), {4: "game", 5: "game", 6: "game"})
        windows = {2: "steam", 3: "steam_app_1", 9: "steam_app_1", 10: "steam_app_123"}
        self.assertEqual(self.moves(*tasks, windows=windows),
                         {4: "game", 5: "game", 6: "game", 10: "game"})

    def test_gamescope_priority_does_not_spread_to_steam_or_the_game(self):
        tasks = [
            task(2, "gamescope"), task(3, "steam", parent=2), task(4, "steamwebhelper", parent=3),
            task(5, "reaper", "SteamLaunch", "AppId=730", parent=3),
            task(6, "gamescope", parent=5), task(7, "proton", parent=6),
            task(8, "game.exe", parent=7), task(9, "other", parent=2),
        ]
        self.assertEqual(self.moves(*tasks, windows=None), {
            2: "gamescope", 5: "game", 6: "gamescope-game", 7: "game", 8: "game",
        })

    def test_gamescope_started_after_steam_tree_moved(self):
        game = Path("qos-game-5.scope")
        compositor = replace(task(6, "gamescope-wl"), scope=game)
        player = replace(task(7, "game.exe", parent=6), scope=game)
        self.assertEqual(self.moves(compositor, player), {6: "gamescope-game"})

        for scope, kind in (("qos-gamescope-game-6.scope", "game"), ("qos-gamescope-6.scope", "normal")):
            moved = replace(compositor, scope=Path(scope))
            child = replace(player, scope=moved.scope)
            self.assertEqual(self.moves(moved, child), {7: kind})

    def test_fork_during_placement_follows_its_parent(self):
        self.assertEqual(self.moves(task(3, "worker", parent=2), inherited={2: ("game", 2)}), {3: "game"})

    def test_only_sustained_headless_background_work_under_contention(self):
        job = task(2, "render")
        for now in (0, 8):
            self.assertEqual(self.moves(self.shell, replace(job, cpu=now), now=now, pressure=False), {})
            self.assertFalse(self.activity.samples)
        for now in (10, 14):
            self.assertEqual(self.moves(self.shell, replace(job, cpu=now), now=now), {})
        self.assertEqual(self.moves(self.shell, replace(job, cpu=18), now=18), {2: "auto"})
        self.assertEqual(self.moves(self.shell, replace(job, start=200, cpu=24), now=24), {})
        self.assertEqual(self.moves(self.shell, replace(job, start=200, cpu=32), now=32, windows=None), {})

    def test_foreground_window_and_cooldown_restore_priority(self):
        job = replace(task(2, "render"), scope=Path("qos-auto-2.scope"))
        self.assertEqual(self.moves(job, now=0), {})
        self.assertEqual(self.moves(job, now=29, pressure=False), {})
        self.assertEqual(self.moves(job, now=30, pressure=False), {2: "normal"})
        self.assertEqual(self.moves(replace(job, foreground=2)), {2: "normal"})
        child = replace(task(3, "renderer", parent=2), scope=job.scope, group=2)
        self.assertEqual(self.moves(job, child, windows={3: "editor"}), {2: "normal", 3: "normal"})


if __name__ == "__main__":
    unittest.main()
