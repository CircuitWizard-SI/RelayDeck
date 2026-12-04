import http.server
import json
import socket
import socketserver
import struct
import threading
import time

TARGET = '192.0.2.99'
PROFILE_PORT = 18311
WEB_PORT = 18314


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
            request = b''
            while b'\r\n\r\n' not in request and len(request) < 8192:
                request += read(sock, 1)
            line = request.split(b'\r\n', 1)[0]
            print('PROXIED', self.server.server_address[1], line.decode(), flush=True)
            if b' /probe ' in line:
                time.sleep(.08 if self.server.server_address[1] == 18312 else .14)
                sock.sendall(b'HTTP/1.1 204 No Content\r\nConnection: close\r\n\r\n')
            else:
                body = b'<html><title>VPN passage confirmed</title><h1>VPN passage confirmed</h1></html>'
                sock.sendall(b'HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nConnection: close\r\nContent-Length: ' + str(len(body)).encode() + b'\r\n\r\n' + body)
        except (EOFError, OSError):
            pass


class Profile(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != '/qa.json':
            self.send_error(404)
            return
        data = json.dumps({'outbounds': [
            {'type': 'socks', 'tag': 'QA JP One', 'server': '10.0.2.2', 'server_port': 18312, 'version': '5'},
            {'type': 'socks', 'tag': 'QA JP Two', 'server': '10.0.2.2', 'server_port': 18313, 'version': '5'},
        ]}).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Profile-Title', 'RelayDeck VPN Regression QA')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)


class Server(socketserver.ThreadingTCPServer):
    daemon_threads = True
    allow_reuse_address = True


class Direct(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        print('DIRECT', self.path, flush=True)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b'<html><title>Direct passage confirmed</title></html>')

threading.Thread(target=http.server.ThreadingHTTPServer(('127.0.0.1', WEB_PORT), Direct).serve_forever, daemon=True).start()

with Server(('127.0.0.1', 18312), Socks) as one, Server(('127.0.0.1', 18313), Socks) as two:
    for server in (one, two):
        threading.Thread(target=server.serve_forever, daemon=True).start()
    http.server.ThreadingHTTPServer(('127.0.0.1', PROFILE_PORT), Profile).serve_forever()
