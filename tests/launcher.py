#!/usr/bin/env python3
"""How julia and pluto behave in a terminal: Ctrl-C, and being killed.

    guix shell .#default -- python3 tests/launcher.py
"""

import os
import pty
import select
import signal
import sys
import time
from concurrent.futures import ThreadPoolExecutor


class Terminal:
    """A program in a terminal of its own."""

    def __init__(self, *command):
        self.output = b""
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            os.environ["TERM"] = "xterm"
            os.execvp(command[0], command)

    def type(self, text):
        self.output = b""
        os.write(self.fd, text.encode())

    def expect(self, text, seconds=60):
        end = time.time() + seconds
        while text.encode() not in self.output:
            if time.time() > end:
                raise AssertionError(f"no {text!r} in {self.output[-800:]!r}")
            if select.select([self.fd], [], [], 0.5)[0]:
                try:
                    self.output += os.read(self.fd, 65536)
                except OSError:
                    raise AssertionError(f"ended before {text!r}: {self.output[-800:]!r}")

    def status(self, seconds=30):
        end = time.time() + seconds
        while time.time() < end:
            if select.select([self.fd], [], [], 0.1)[0]:
                try:
                    self.output += os.read(self.fd, 65536)
                except OSError:
                    pass
            pid, status = os.waitpid(self.pid, os.WNOHANG)
            if pid:
                return os.waitstatus_to_exitcode(status)
        raise AssertionError("still running")

    def descendants(self):
        children = {}
        for entry in filter(str.isdigit, os.listdir("/proc")):
            try:
                with open(f"/proc/{entry}/stat") as file:
                    parent = int(file.read().rpartition(")")[2].split()[1])
            except OSError:
                continue
            children.setdefault(parent, []).append(int(entry))
        found, todo = [], [self.pid]
        while todo:
            new = children.get(todo.pop(), [])
            found += new
            todo += new
        return found


def all_gone(pids, seconds=15):
    end = time.time() + seconds
    while time.time() < end:
        if not any(os.path.exists(f"/proc/{pid}") for pid in pids):
            return True
        time.sleep(0.2)
    return False


def test_interrupt_keeps_the_repl():
    julia = Terminal("julia", "--startup-file=no")
    julia.expect("julia>")
    julia.type('println("run", "ning"); while true; sleep(0.01); end\n')
    julia.expect("running")
    julia.type("\x03")
    julia.expect("InterruptException")
    julia.type("println(1000 + 42)\n")
    julia.expect("1042")
    julia.type("exit(3)\n")
    assert julia.status() == 3


def test_kill_leaves_nothing_behind():
    julia = Terminal("julia", "--startup-file=no", "-e",
                     'println("run", "ning"); sleep(600)')
    julia.expect("running")
    processes = julia.descendants()
    assert processes
    os.kill(julia.pid, signal.SIGTERM)
    julia.status()
    assert all_gone(processes)


def test_interrupt_closes_pluto():
    pluto = Terminal("pluto", "--no-browser")
    pluto.expect("to stop Pluto", 110)
    # Right after that line, Pluto ends without its closing message.
    time.sleep(1)
    processes = pluto.descendants()
    # While Pluto still updates the package registry in the background, that
    # task can take the first Ctrl-C.
    for press in range(3):
        pluto.type("\x03")
        try:
            status = pluto.status(10)
            break
        except AssertionError:
            if press == 2:
                raise
    assert status == 0, pluto.output
    assert b"Closing Pluto" in pluto.output, pluto.output
    assert all_gone(processes)


def main():
    tests = {name: function for name, function in globals().items()
             if name.startswith("test_")}
    failed = False
    with ThreadPoolExecutor() as pool:
        futures = {name: pool.submit(test) for name, test in tests.items()}
        for name, future in futures.items():
            error = future.exception()
            failed |= error is not None
            print("not ok" if error else "ok", name, error or "", flush=True)
    sys.exit(failed)


if __name__ == "__main__":
    main()
