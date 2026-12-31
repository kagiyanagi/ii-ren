#!/usr/bin/env python3
"""See the login screen without logging out: SDDM's own greeter on a stand-in for its daemon.

    login-greeter.py THEME [--password open] [--delay 1.2] [--say TEXT] [--log FILE]

THEME is a folder made by scripts/login/login_theme.py build. The daemon's half of SDDM's
socket is played here: --password is the one that is right, --say is what PAM adds to a
refusal, and off, restart and sleep are only written down. SDDM itself is never touched.
"""
import argparse
import os
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time

LOGIN, POWER_OFF, REBOOT, SUSPEND = 1, 2, 3, 4
HOST_NAME, CAPABILITIES, SUCCEEDED, FAILED, INFORMATION = range(5)
CAN_POWER_OFF, CAN_REBOOT, CAN_SUSPEND = 1, 2, 4


def qstring(text):
    data = text.encode("utf-16-be")
    return struct.pack(">I", len(data)) + data


class Daemon:
    def __init__(self, options):
        self.options = options
        self.path = os.path.join(tempfile.mkdtemp(prefix="login-greeter-"), "socket")
        self.server = socket.socket(socket.AF_UNIX)
        self.server.bind(self.path)
        self.server.listen()
        threading.Thread(target=self.serve, daemon=True).start()

    def log(self, *words):
        line = " ".join(str(word) for word in words)
        print(line, flush=True)
        if self.options.log:
            with open(self.options.log, "a") as file:
                file.write(line + "\n")

    def serve(self):
        while True:
            connection, _ = self.server.accept()
            threading.Thread(target=self.talk, args=(connection,), daemon=True).start()

    def talk(self, connection):
        def number():
            return struct.unpack(">I", connection.recv(4, socket.MSG_WAITALL))[0]

        def text():
            length = number()
            return "" if length in (0, 0xFFFFFFFF) else connection.recv(length, socket.MSG_WAITALL).decode("utf-16-be")

        def send(message, data=b""):
            connection.sendall(struct.pack(">I", message) + data)

        try:
            while True:
                message = number()
                if message == 0:
                    send(CAPABILITIES, struct.pack(">I", self.options.can))
                    send(HOST_NAME, qstring("nest"))
                    self.log("connected")
                elif message == LOGIN:
                    user, password, _, session = text(), text(), number(), text()
                    right = password == self.options.password
                    self.log("login", user, "right" if right else "wrong", session)
                    time.sleep(self.options.delay)
                    if not right and self.options.say:
                        send(INFORMATION, qstring(self.options.say))
                    send(SUCCEEDED if right else FAILED)
                else:
                    self.log({POWER_OFF: "power off", REBOOT: "restart", SUSPEND: "sleep"}.get(message, f"message {message}"))
        except (struct.error, OSError):
            self.log("gone")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("theme")
    parser.add_argument("--password", default="open")
    parser.add_argument("--delay", type=float, default=1.2)
    parser.add_argument("--say", default="")
    parser.add_argument("--can", type=int, default=CAN_POWER_OFF | CAN_REBOOT | CAN_SUSPEND)
    parser.add_argument("--log", default="")
    options = parser.parse_args()
    daemon = Daemon(options)
    environment = dict(os.environ, QML_XHR_ALLOW_FILE_READ="1", QT_FFMPEG_DECODING_HW_DEVICE_TYPES="vaapi")
    environment.pop("QT_IM_MODULE", None)
    sys.exit(subprocess.run(["sddm-greeter-qt6", "--socket", daemon.path, "--theme", os.path.abspath(options.theme)],
                            env=environment, check=False).returncode)


if __name__ == "__main__":
    main()
