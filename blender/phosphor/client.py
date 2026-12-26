"""The Phosphor program as a helper: `phosphor serve` and its protocol
(src/cli/serve.zig)."""

import atexit
import os
import shutil
import subprocess
import threading

import bpy  # pyright: ignore[reportMissingImports]
import numpy as np  # pyright: ignore[reportMissingImports]

RECORD = 9
PROGRAM = 'phosphor.exe' if os.name == 'nt' else 'phosphor'


class PhosphorError(Exception):
    """In words for the user."""


def preferences():
    return bpy.context.preferences.addons[__package__].preferences


def program():
    """The program's path: the add-on's preference, or on PATH."""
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
        command = [program(), 'serve']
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

    def ask(self, line, payload=b''):
        """The words after `ok`."""
        if '\n' in line:
            raise PhosphorError('A path cannot have a line break')
        self.start()
        try:
            self.process.stdin.write(line.encode() + b'\n')
            self.process.stdin.write(payload)
            self.process.stdin.flush()
            words = self.process.stdout.readline().decode().split()
        except OSError:
            words = []
        if not words:
            self.stop()
            raise PhosphorError(
                'The Phosphor program ended; is it version 1.0.0 or later?'
            )
        if words[0] != 'ok':
            raise PhosphorError(f"{line.split(' ')[0]}: {' '.join(words[1:])}")
        return words[1:]

    def read(self, count):
        data = self.process.stdout.read(count)
        if len(data) != count:
            self.stop()
            raise PhosphorError('The Phosphor program ended')
        return data

    def model(self, path):
        """Records of nine numbers, and whether it is parametric."""
        with self.lock:
            count, parametric = map(int, self.ask(f'model {path}'))
            data = self.read(count * RECORD * 4)
        return np.frombuffer(data, '<f4').reshape(-1, RECORD), bool(parametric)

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
            self.seconds = float(self.ask(f'show {path}')[0])
            size = int(self.ask('problems')[0])
            self.problems = (
                self.read(size).decode(errors='replace').splitlines()
            )
            self.show = key

    def frame(self, size, look, records, show='', time=0.0):
        """Rows from the bottom of red, green, blue and alpha bytes.
        `look` is exposure, beam width and whether the light is white.
        """
        with self.lock:
            if show:
                self.load(show)
            exposure, width, white = look
            when = f'{max(time, 0.0):.6f}' if show else '-'
            line = (
                f'frame {size} {exposure:.6f} {width:.6f} {int(white)} '
                f'{when} {len(records)}'
            )
            count = int(self.ask(line, records.astype('<f4').tobytes())[0])
            data = self.read(count)
        return np.frombuffer(data, np.uint8).reshape(size, size, 4)


CLIENTS = {}


def client(use):
    """`use` is 'view' or 'render'."""
    return CLIENTS.setdefault(use, Client())


@atexit.register
def stop_all():
    for one in CLIENTS.values():
        one.stop()
    CLIENTS.clear()
