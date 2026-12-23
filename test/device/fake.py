"""Test double: a Cisco IOS style SSH device, plus web and mail servers that record the alerts they receive."""

import http.server
import pathlib
import socket
import threading

import paramiko
from aiosmtpd.controller import Controller

DATA = pathlib.Path("/data")
LOGIN = ("backup", "test-login")
PROMPT = "core-sw-01#"
KEY = paramiko.RSAKey.generate(2048)


class Alerts(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        with (DATA / "alerts.log").open("ab") as log:
            log.write(self.path.encode() + b" " + body.replace(b"\n", b" ") + b"\n")
        self.send_response(200)
        self.end_headers()

    do_GET = do_POST


class Mail:
    async def handle_DATA(self, server, session, envelope):
        with (DATA / "mail.log").open("ab") as log:
            log.write(" ".join(envelope.rcpt_tos).encode() + b"\n" + envelope.content + b"\n")
        return "250 OK"


class Login(paramiko.ServerInterface):
    def check_channel_request(self, kind, chanid):
        return paramiko.OPEN_SUCCEEDED

    def get_allowed_auths(self, username):
        return "password"

    def check_auth_password(self, username, password):
        return paramiko.AUTH_SUCCESSFUL if (username, password) == LOGIN else paramiko.AUTH_FAILED

    def check_channel_pty_request(self, *args):
        return True

    def check_channel_shell_request(self, channel):
        return True


def answer(command):
    if command == "show version":
        return "Cisco IOS Software, C2960X Software (C2960X-UNIVERSALK9-M), Version 15.2(7)E8, RELEASE SOFTWARE\n"
    if command == "show running-config":
        config = (DATA / "running-config").read_text()
        return f"Building configuration...\n\nCurrent configuration : {len(config)} bytes\n{config}"
    return ""


def session(client):
    transport = paramiko.Transport(client)
    transport.add_server_key(KEY)
    transport.start_server(server=Login())
    channel = transport.accept(20)
    if channel is None:
        return
    channel.send(PROMPT.encode())
    line = ""
    while data := channel.recv(1024):
        for char in data.decode():
            if char not in "\r\n":
                line += char
                continue
            command, line = line.strip(), ""
            if command == "exit":
                transport.close()
                return
            output = answer(command).replace("\n", "\r\n")
            channel.sendall(f"{command}\r\n{output}{PROMPT}".encode())


threading.Thread(target=http.server.ThreadingHTTPServer(("", 8080), Alerts).serve_forever, daemon=True).start()
Controller(Mail(), hostname="0.0.0.0", port=25).start()
server = socket.create_server(("", 22))
print("ready")
while True:
    threading.Thread(target=session, args=(server.accept()[0],), daemon=True).start()
