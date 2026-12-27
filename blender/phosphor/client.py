"""The Phosphor program as a helper: `phosphor renderer` and its messages
(src/link/message.zig), little-endian, each with its length before it."""

import atexit
import os
import shutil
import struct
import subprocess
import threading

import bpy  # pyright: ignore[reportMissingImports]
import numpy as np  # pyright: ignore[reportMissingImports]

RECORD = 9
# The numbers of the messages in src/link/message.zig.
ASK_MODEL, ASK_SHOW, ASK_FRAME = 0, 1, 2
REFUSED = 0
ANSWERS = {ASK_MODEL: 1, ASK_SHOW: 2, ASK_FRAME: 3}
PROGRAM = 'phosphor.exe' if os.name == 'nt' else 'phosphor'


class PhosphorError(Exception):
    """A message for the user."""


def preferences():
    return bpy.context.preferences.addons[__package__].preferences


def program():
    """The path of the program: from the preferences, or on PATH."""
    chosen = preferences().program
    if chosen:
        path = bpy.path.abspath(chosen)
        if os.path.isdir(path):
            path = os.path.join(path, PROGRAM)
        if os.path.isfile(path):
            return path
        raise PhosphorError(f'No Phosphor program at {path}')
    found = shutil.which('phosphor')
    if found:
        return found
    raise PhosphorError("Set the Phosphor program in the add-on's preferences")


class Client:
    """One running program. Viewports and renders use one each, since
    each is at a time of its own in the show."""

    def __init__(self):
        self.lock = threading.RLock()
        self.process = None
        self.command = None
        self.show = None
        self.seconds = 0.0
        self.problems = []

    def start(self):
        command = [program(), 'renderer']
        for option, value in (
            ('--dsuser', preferences().dsuser),
            ('--ad', preferences().library),
        ):
            if value:
                command += [option, bpy.path.abspath(value)]
        if (
            self.process
            and self.process.poll() is None
            and command == self.command
        ):
            return
        self.stop()
        flags = subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0
        try:
            self.process = subprocess.Popen(
                command,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                cwd=os.path.dirname(command[0]) or None,
                creationflags=flags,
            )
        except OSError as error:
            raise PhosphorError(f'Cannot run {command[0]}: {error}') from error
        self.command = command

    def stop(self):
        with self.lock:
            process, self.process, self.show = self.process, None, None
            if process is None:
                return
            process.stdin.close()
            try:
                process.wait(2)
            except subprocess.TimeoutExpired:
                process.kill()
            process.stdout.close()

    def ask(self, what, *parts):
        """The answer after its number, as a memoryview."""
        self.start()
        size = 4 + sum(len(part) for part in parts)
        try:
            self.process.stdin.write(struct.pack('<II', size, what))
            for part in parts:
                self.process.stdin.write(part)
            self.process.stdin.flush()
        except OSError as error:
            raise self.ended() from error
        size = struct.unpack('<I', self.read(4))[0]
        answer = memoryview(self.read(size))
        number = struct.unpack_from('<I', answer)[0]
        if number == REFUSED:
            raise PhosphorError(bytes(answer[8:]).decode(errors='replace'))
        if number != ANSWERS[what]:
            raise self.ended()
        return answer[4:]

    def ended(self):
        self.stop()
        return PhosphorError(
            'The Phosphor program ended; is it as new as the add-on?'
        )

    def read(self, count):
        data = self.process.stdout.read(count)
        if len(data) != count:
            raise self.ended()
        return data

    def model(self, path):
        """Records of nine numbers, and whether it is parametric."""
        with self.lock:
            answer = self.ask(ASK_MODEL, *text(path))
        records = np.frombuffer(answer[5:], '<f4').reshape(-1, RECORD)
        return records, bool(answer[0])

    def load(self, path):
        """Loads the show if it is another one or has changed."""
        with self.lock:
            self.start()
            try:
                key = path, os.path.getmtime(path)
            except OSError as error:
                raise PhosphorError(f'Cannot read {path}') from error
            if self.show == key:
                return
            self.show = None
            answer = self.ask(ASK_SHOW, *text(path))
            self.seconds = struct.unpack_from('<d', answer)[0]
            problems = bytes(answer[12:]).decode(errors='replace')
            self.problems = problems.splitlines()
            self.show = key

    def frame(self, size, look, records, show='', time=0.0):
        """Rows from the bottom of red, green, blue, and alpha bytes.
        `look` is exposure, beam width, and whether the light is white.
        """
        with self.lock:
            if show:
                self.load(show)
            exposure, width, white = look
            numbers = records.astype('<f4').tobytes()
            answer = self.ask(
                ASK_FRAME,
                struct.pack('<Iff', size, exposure, width),
                struct.pack('<??', white, bool(show)),
                struct.pack('<d', max(time, 0.0)) if show else b'',
                struct.pack('<I', len(numbers) // 4),
                numbers,
            )
        return np.frombuffer(answer[4:], np.uint8).reshape(size, size, 4)


def text(words):
    data = words.encode()
    return struct.pack('<I', len(data)), data


CLIENTS = {}


def client(use):
    """`use` is 'view' or 'render'."""
    return CLIENTS.setdefault(use, Client())


@atexit.register
def stop_all():
    for one in CLIENTS.values():
        one.stop()
    CLIENTS.clear()
