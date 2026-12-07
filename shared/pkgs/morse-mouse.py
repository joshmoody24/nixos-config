"""Type with the mouse in Morse code: left click is a dot, right is a dash.

morse-mouse          run the daemon
morse-mouse toggle   turn Morse mode on or off
morse-mouse watch    print waybar JSON whenever the state changes
"""

import asyncio
import json
import os
import sys
import time

import evdev
from evdev import ecodes as e

SOCKET = os.path.join(os.environ["XDG_RUNTIME_DIR"], "morse-mouse.sock")
NAME = "morse-mouse"
LETTER_TIMEOUT = 0.4
WHEEL_DEBOUNCE = 0.1
RESCAN_INTERVAL = 2

TOGGLE = e.BTN_SIDE
END_LETTER = e.BTN_EXTRA

LETTERS = {
    ".-": "a", "-...": "b", "-.-.": "c", "-..": "d", ".": "e",
    "..-.": "f", "--.": "g", "....": "h", "..": "i", ".---": "j",
    "-.-": "k", ".-..": "l", "--": "m", "-.": "n", "---": "o",
    ".--.": "p", "--.-": "q", ".-.": "r", "...": "s", "-": "t",
    "..-": "u", "...-": "v", ".--": "w", "-..-": "x", "-.--": "y",
    "--..": "z",
    "-----": "0", ".----": "1", "..---": "2", "...--": "3",
    "....-": "4", ".....": "5", "-....": "6", "--...": "7",
    "---..": "8", "----.": "9",
    ".-.-.-": ".", "--..--": ",", "..--..": "?", ".----.": "'",
    "-..-.": "/", "-....-": "-", "-.-.--": "!", "---...": ":",
}

# Characters typed with shift held, by the key they share with another.
SHIFTED = {"?": e.KEY_SLASH, "!": e.KEY_1, ":": e.KEY_SEMICOLON}
UNSHIFTED = {
    ".": e.KEY_DOT, ",": e.KEY_COMMA, "'": e.KEY_APOSTROPHE,
    "/": e.KEY_SLASH, "-": e.KEY_MINUS,
}


def key_for(char):
    if char in SHIFTED:
        return SHIFTED[char], True
    if char in UNSHIFTED:
        return UNSHIFTED[char], False
    return e.ecodes[f"KEY_{char.upper()}"], False


def is_mouse_with_thumb_buttons(device):
    caps = device.capabilities()
    buttons = caps.get(e.EV_KEY, [])
    return (
        not device.name.startswith(NAME)
        and e.REL_X in caps.get(e.EV_REL, [])
        and {e.BTN_LEFT, TOGGLE, END_LETTER} <= set(buttons)
    )


def device_nodes():
    """(path, inode) pairs. A replugged device can reuse a path, but its node
    is new."""
    nodes = set()
    for path in evdev.list_devices():
        try:
            nodes.add((path, os.stat(path).st_ino))
        except FileNotFoundError:
            pass
    return nodes


class Morse:
    def __init__(self):
        typed = [key_for(c)[0] for c in LETTERS.values()]
        self.keyboard = evdev.UInput(
            {e.EV_KEY: typed + [e.KEY_LEFTSHIFT, e.KEY_SPACE,
                                e.KEY_BACKSPACE, e.KEY_ENTER]},
            name=f"{NAME} keyboard",
        )
        self.enabled = False
        self.pending = ""
        self.letter_timer = None
        self.last_wheel = 0.0
        self.watchers = set()
        self.mouse_tasks = {}

    def status(self):
        text = f"morse {self.pending}".rstrip() if self.enabled else ""
        return json.dumps({"text": text}) + "\n"

    def broadcast(self):
        line = self.status().encode()
        for writer in list(self.watchers):
            try:
                writer.write(line)
            except ConnectionError:
                self.watchers.discard(writer)

    def toggle(self):
        self.enabled = not self.enabled
        self.pending = ""
        self.cancel_timer()
        self.broadcast()

    def cancel_timer(self):
        if self.letter_timer:
            self.letter_timer.cancel()
            self.letter_timer = None

    def add_signal(self, signal):
        self.pending += signal
        self.cancel_timer()
        self.letter_timer = asyncio.get_running_loop().call_later(
            LETTER_TIMEOUT, self.end_letter)
        self.broadcast()

    def end_letter(self):
        self.cancel_timer()
        char = LETTERS.get(self.pending)
        self.pending = ""
        if char:
            code, shift = key_for(char)
            self.tap(code, shift)
        self.broadcast()

    def tap(self, code, shift=False):
        if shift:
            self.keyboard.write(e.EV_KEY, e.KEY_LEFTSHIFT, 1)
        self.keyboard.write(e.EV_KEY, code, 1)
        self.keyboard.write(e.EV_KEY, code, 0)
        if shift:
            self.keyboard.write(e.EV_KEY, e.KEY_LEFTSHIFT, 0)
        self.keyboard.syn()

    def handle_press(self, code):
        """Act on a button press. Returns whether it was consumed."""
        if code == TOGGLE:
            self.toggle()
            return True
        if not self.enabled:
            return False
        if code == e.BTN_LEFT:
            self.add_signal(".")
        elif code == e.BTN_RIGHT:
            self.add_signal("-")
        elif code == END_LETTER:
            self.end_letter()
        elif code == e.BTN_MIDDLE:
            self.end_letter()
            self.tap(e.KEY_ENTER)
        else:
            return False
        return True

    def handle_wheel(self, code, value):
        """Act on a wheel step. Returns whether it was consumed."""
        if not self.enabled:
            return False
        if code == e.REL_WHEEL_HI_RES:
            return True
        if code != e.REL_WHEEL:
            return False
        # One flick of the wheel can send several steps.
        now = time.monotonic()
        if now - self.last_wheel >= WHEEL_DEBOUNCE:
            self.end_letter()
            self.tap(e.KEY_SPACE if value > 0 else e.KEY_BACKSPACE)
        self.last_wheel = now
        return True

    async def run_mouse(self, device):
        try:
            await self.pass_through(device)
        except OSError as error:
            print(f"Lost {device.name} at {device.path}: {error}", flush=True)
        finally:
            del self.mouse_tasks[device.path]

    async def pass_through(self, device):
        """Pass the mouse through, minus whatever Morse mode consumes."""
        # A release must follow its press wherever the press went, or a
        # toggle mid-click would leave an app holding the button down.
        consumed = set()
        name = f"{NAME} {device.name}"
        with evdev.UInput.from_device(device, name=name) as passthrough:
            device.grab()
            async for event in device.async_read_loop():
                if event.type == e.EV_KEY and event.value == 1:
                    if self.handle_press(event.code):
                        consumed.add(event.code)
                        continue
                elif event.type == e.EV_KEY and event.value == 0:
                    if event.code in consumed:
                        consumed.discard(event.code)
                        continue
                elif event.type == e.EV_REL:
                    if self.handle_wheel(event.code, event.value):
                        continue
                passthrough.write_event(event)

    async def watch_for_mice(self):
        # Opening a device takes ~15ms and stalls every mouse passing through
        # here, so each device node is opened only once.
        checked = set()
        while True:
            nodes = device_nodes()
            checked &= nodes
            for node in nodes - checked:
                path = node[0]
                try:
                    device = evdev.InputDevice(path)
                except OSError:
                    continue
                checked.add(node)
                if is_mouse_with_thumb_buttons(device):
                    print(f"Grabbing {device.name} at {path}", flush=True)
                    self.mouse_tasks[path] = asyncio.create_task(
                        self.run_mouse(device))
                else:
                    device.close()
            await asyncio.sleep(RESCAN_INTERVAL)

    async def serve_client(self, reader, writer):
        command = (await reader.readline()).decode().strip()
        if command == "toggle":
            self.toggle()
            writer.close()
        elif command == "watch":
            self.watchers.add(writer)
            writer.write(self.status().encode())

    async def run(self):
        if os.path.exists(SOCKET):
            os.remove(SOCKET)
        await asyncio.start_unix_server(self.serve_client, SOCKET)
        await self.watch_for_mice()


async def toggle():
    _, writer = await asyncio.open_unix_connection(SOCKET)
    writer.write(b"toggle\n")
    await writer.drain()
    writer.close()


async def watch():
    # waybar starts before the daemon and outlives its restarts.
    while True:
        try:
            reader, writer = await asyncio.open_unix_connection(SOCKET)
            writer.write(b"watch\n")
            async for line in reader:
                sys.stdout.write(line.decode())
                sys.stdout.flush()
        except OSError:
            pass
        print(json.dumps({"text": ""}), flush=True)
        await asyncio.sleep(RESCAN_INTERVAL)


def main():
    command = sys.argv[1] if len(sys.argv) > 1 else "daemon"
    if command == "toggle":
        asyncio.run(toggle())
    elif command == "watch":
        asyncio.run(watch())
    elif command == "daemon":
        asyncio.run(Morse().run())
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
