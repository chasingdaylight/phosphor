"""The Phosphor program as a helper: `phosphor renderer` and its messages
(src/link/message.zig), little-endian, each with its length before it."""

import atexit
import json
import os
import shutil
import struct
import subprocess
import threading

import bpy  # pyright: ignore[reportMissingImports]
import numpy as np  # pyright: ignore[reportMissingImports]

PROGRAM = 'phosphor.exe' if os.name == 'nt' else 'phosphor'


class PhosphorError(Exception):
    """A message for the user."""


def preference(name):
    """Empty while the add-on is being turned on: it has none yet."""
    addon = bpy.context.preferences.addons.get(__package__)
    return getattr(addon and addon.preferences, name, '')


def program():
    """The path of the program: from the preferences, or on PATH."""
    chosen = preference('program')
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
    raise PhosphorError("Set the Phosphor program in the add-on preferences")


def no_window():
    return subprocess.CREATE_NO_WINDOW if os.name == 'nt' else 0


# By the path of the program and when it was last written.
FACTS = {}


def facts():
    """What `phosphor facts` says: the numbers of the messages and the
    beam, so that the add-on has no copies of them."""
    path = program()
    key = path, os.path.getmtime(path)
    if key not in FACTS:
        try:
            said = subprocess.run(
                [path, 'facts'],
                capture_output=True,
                check=True,
                timeout=10,
                creationflags=no_window(),
            )
            found = json.loads(said.stdout)
        except (OSError, subprocess.SubprocessError, ValueError) as error:
            raise PhosphorError(
                f'{path} does not answer; is it as new as the add-on?'
            ) from error
        FACTS.clear()
        FACTS[key] = found
    return FACTS[key]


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
            ('--dsuser', preference('dsuser')),
            ('--ad', preference('library')),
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
        try:
            self.process = subprocess.Popen(
                command,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
                cwd=os.path.dirname(command[0]) or None,
                creationflags=no_window(),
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
        known = facts()
        size = 4 + sum(len(part) for part in parts)
        try:
            number = known['ask'][what]
            self.process.stdin.write(struct.pack('<II', size, number))
            for part in parts:
                self.process.stdin.write(part)
            self.process.stdin.flush()
        except OSError as error:
            raise self.ended() from error
        size = struct.unpack('<I', self.read(4))[0]
        answer = memoryview(self.read(size))
        number = struct.unpack_from('<I', answer)[0]
        if number == known['refused']:
            raise PhosphorError(bytes(answer[8:]).decode(errors='replace'))
        if number != known['answers'][what]:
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
            answer = self.ask('model', *text(path))
        records = np.frombuffer(answer[5:], '<f4')
        records = records.reshape(-1, facts()['record'])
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
            answer = self.ask('show', *text(path))
            self.seconds = struct.unpack_from('<d', answer)[0]
            problems = bytes(answer[12:]).decode(errors='replace')
            self.problems = problems.splitlines()
            self.show = key

    def frame(self, size, look, records, show='', time=0.0):
        """Rows from the bottom of red, green, blue, and alpha bytes.
        `look` is exposure, beam width, and beam saturation in percent.
        """
        with self.lock:
            if show:
                self.load(show)
            exposure, width, saturation = look
            numbers = records.astype('<f4').tobytes()
            answer = self.ask(
                'frame',
                # cspell:ignore Ifff
                struct.pack('<Ifff', size, exposure, width, saturation),
                struct.pack('<?', bool(show)),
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
