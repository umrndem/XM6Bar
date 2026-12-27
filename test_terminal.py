"""Smoke-test the XM6 Terminal UI in demo mode, without using Bluetooth."""
import fcntl
import os
from pathlib import Path
import pty
import re
import select
import struct
import subprocess
import termios
import time


def exercise(cols, rows, key):
    master, slave = pty.openpty()
    original = termios.tcgetattr(master)

    def resize(width, height):
        size = struct.pack("HHHH", height, width, 0, 0)
        fcntl.ioctl(slave, termios.TIOCSWINSZ, size)

    def controlling_tty():
        os.setsid()
        fcntl.ioctl(0, termios.TIOCSCTTY, 0)  # Deliver Ctrl-C to the app.

    def expect(pattern):
        deadline = time.monotonic() + 4
        data = b""
        while not re.search(pattern, data):
            timeout = max(0, deadline - time.monotonic())
            if not select.select([master], [], [], timeout)[0]:
                raise AssertionError(f"Missing {pattern!r} in {data[-500:]!r}")
            data += os.read(master, 8192)
        return data

    resize(cols, rows)
    app = Path(__file__).resolve().with_name("xm6")
    proc = subprocess.Popen([str(app), "--demo"], stdin=slave, stdout=slave,
                            stderr=slave, preexec_fn=controlling_tty,
                            env=dict(os.environ, TERM="xterm-256color"))
    try:
        worn = rb"(?<!NOT )WORN\b"
        assert b"\x1b[?1049h" in expect(worn)
        if key == b"q":
            expect(b"NOT WORN")
            expect(b"DISCONNECTED")
            resize(40, 10)
            expect(worn)
        os.write(master, key)
        expect(rb"\x1b\[\?1049l")
        assert proc.wait(timeout=3) == 0
        # macOS revokes the slave when the controlling process exits.
        assert termios.tcgetattr(master) == original, "Terminal settings changed"
        print(f"PASS {cols}x{rows}, exit via {key!r}")
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        os.close(master)
        os.close(slave)


if __name__ == "__main__":
    exercise(80, 24, b"q")
    exercise(40, 10, b"\x03")
