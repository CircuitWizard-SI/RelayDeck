import http.server
import select
import json
import socket
import socketserver
import struct
import threading
import time

TARGET = '192.0.2.99'
PROFILE_PORT = 28311
WEB_PORT = 28314


def read(sock, n):
    data = b''
    while len(data) < n:
        part = sock.recv(n - len(data))
        if not part:
            raise EOFError()
        data += part
    return data


class Socks(socketserver.BaseRequestHandler):
    def handle(self):
        sock = self.request
        sock.settimeout(5)
        print('ACCEPT', self.server.server_address[1], flush=True)
        try:
            _, n = read(sock, 2)
            read(sock, n)
            sock.sendall(b'\x05\0')
            _, command, _, kind = read(sock, 4)
            if kind == 3:
                host = read(sock, read(sock, 1)[0]).decode()
            else:
                host = socket.inet_ntop(socket.AF_INET if kind == 1 else socket.AF_INET6, read(sock, 4 if kind == 1 else 16))
            port = struct.unpack('!H', read(sock, 2))[0]
            if command != 1 or host not in (TARGET, '10.0.2.2') or port != WEB_PORT:
                sock.sendall(b'\x05\x05\0\x01' + b'\0' * 6)
                print('blocked', host, port, flush=True)
                return
            sock.sendall(b'\x05\0\0\x01' + b'\0' * 6)
            with socket.create_connection(('127.0.0.1', self.server.server_address[1] + 10)) as upstream:
                peers = {sock: upstream, upstream: sock}
                while ready := select.select(list(peers), [], [], 6)[0]:
                    for source in ready:
                        data = source.recv(4096)
                        if not data:
                            return
                        peers[source].sendall(data)
        except (EOFError, OSError) as error:
            print('fixture error', repr(error), flush=True)


class Profile(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != '/qa.json':
            self.send_error(404)
            return
        data = json.dumps({'outbounds': [
            {'type': 'socks', 'tag': '🇭🇰 QA Hong Kong', 'server': '10.0.2.2', 'server_port': 28312, 'version': '5'},
            {'type': 'socks', 'tag': '🇯🇵 QA Japan', 'server': '10.0.2.2', 'server_port': 28313, 'version': '5'},
        ]}).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Profile-Title', 'RelayDeck VPN Regression QA')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)


class Server(socketserver.ThreadingTCPServer):
    daemon_threads = True
    allow_reuse_address = False


class Direct(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def do_HEAD(self):
        time.sleep(.04)
        self.send_response(200)
        self.send_header('Content-Length', '0')
        self.end_headers()

    def do_GET(self):
        port = self.server.server_port - 10
        print('HTTP', port, self.path, flush=True)
        country = 'HK' if port == 28312 else 'JP'
        body = json.dumps({'country_code': country, 'country': country, 'ip': f'192.0.2.{port - 28300}'}).encode() if self.path == '/ipinfo' else str(port).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json' if self.path == '/ipinfo' else 'text/plain')
        self.send_header('Content-Length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

for port in (28322, 28323):
    threading.Thread(target=http.server.ThreadingHTTPServer(('127.0.0.1', port), Direct).serve_forever, daemon=True).start()

with Server(('127.0.0.1', 28312), Socks) as one, Server(('127.0.0.1', 28313), Socks) as two:
    print('FIXTURE READY', flush=True)
    for server in (one, two):
        threading.Thread(target=server.serve_forever, daemon=True).start()
    http.server.ThreadingHTTPServer(('127.0.0.1', PROFILE_PORT), Profile).serve_forever()

