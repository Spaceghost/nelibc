"""Run a standalone netdb smoke binary against private resolver fixtures."""

import os
from pathlib import Path
import socket
import socketserver
import struct
import subprocess
import sys
import tempfile
import threading


def wire_name(name):
    return b"".join(bytes([len(label)]) + label for label in name.split(b".")) + b"\0"


def record(owner, kind, payload):
    return owner + struct.pack("!HHIH", kind, 1, 60, len(payload)) + payload


unexpected_queries = []


def responses(query, tcp=False):
    end = 12
    labels = []
    while query[end]:
        length = query[end]
        labels.append(query[end + 1 : end + 1 + length])
        end += length + 1
    name = b".".join(labels)
    kind = struct.unpack_from("!H", query, end + 1)[0]
    question = query[12 : end + 5]
    owner = b"\xc0\x0c"
    target = wire_name(b"target.fixture.test")
    flags = 0x8180
    records = []
    if name == b"short.fixture.test" and kind == 1:
        records = [record(owner, 1, socket.inet_aton("192.0.2.10"))]
    elif name == b"v6.fixture.test" and kind == 28:
        records = [record(owner, 28, socket.inet_pton(socket.AF_INET6, "2001:db8::10"))]
    elif name in (b"dual.fixture.test", b"v4only.fixture.test", b"v6only.fixture.test",
                  b"offline.fixture.test"):
        # Return both families when asked so post-filtering alone cannot pass.
        if (name == b"offline.fixture.test" or
                (name == b"v4only.fixture.test" and kind != 1) or
                (name == b"v6only.fixture.test" and kind != 28)):
            unexpected_queries.append((name, kind))
        if kind == 1:
            records = [record(owner, 1, socket.inet_aton("192.0.2.20"))]
        elif kind == 28:
            records = [record(owner, 28, socket.inet_pton(socket.AF_INET6, "2001:db8::20"))]
    elif name == b"tcp.fixture.test":
        if tcp:
            records = [record(owner, 1, socket.inet_aton("192.0.2.12"))]
        else:
            flags |= 0x0200
    elif name == b"alias.fixture.test":
        records = [
            record(owner, 5, target),
            record(target, 1, socket.inet_aton("192.0.2.11")),
        ]
    elif name == b"follow.fixture.test":
        records = [record(owner, 5, target)]
    elif name == b"target.fixture.test":
        records = [record(owner, 1, socket.inet_aton("192.0.2.11"))]
    elif name == b"10.2.0.192.in-addr.arpa" and kind == 12:
        records = [record(owner, 12, wire_name(b"short.fixture.test"))]
    elif name == b"partial.fixture.test":
        if kind == 1:
            answer = record(owner, 1, socket.inet_aton("192.0.2.13"))
            records = [answer, answer[:-1]]
    elif name == b"compressed.fixture.test":
        # The suffix begins after the question's first wire label.
        suffix = struct.pack("!H", 0xC000 | (13 + len(labels[0])))
        alias = b"\x06target" + suffix
        records = [record(owner, 5, alias), record(alias, 1, socket.inet_aton("192.0.2.11"))]
    elif name == b"bad.fixture.test":
        records = [record(owner, 1, socket.inet_aton("192.0.2.13"))[:-1]]
    elif name != b"empty.fixture.test":
        flags |= 3
    reply = query[:2] + struct.pack("!HHHHH", flags, 1, len(records), 0, 0) + question + b"".join(records)
    if name == b"short.fixture.test":
        wrong_id = bytes([reply[0] ^ 1]) + reply[1:]
        wrong_question = reply[:13] + b"x" + reply[14:]
        return wrong_id, wrong_question, reply
    return (reply,)


class DatagramHandler(socketserver.BaseRequestHandler):
    def handle(self):
        query, server = self.request
        for response in responses(query):
            server.sendto(response, self.client_address)


class StreamHandler(socketserver.StreamRequestHandler):
    def handle(self):
        size = struct.unpack("!H", self.rfile.read(2))[0]
        response = responses(self.rfile.read(size), tcp=True)[0]
        self.wfile.write(struct.pack("!H", len(response)) + response)


def main():
    with socketserver.TCPServer(("127.0.0.1", 0), StreamHandler) as tcp:
        port = tcp.server_address[1]
        with socketserver.UDPServer(("127.0.0.1", port), DatagramHandler) as udp, tempfile.TemporaryDirectory() as tmp:
            threads = [threading.Thread(target=server.serve_forever) for server in (tcp, udp)]
            for thread in threads:
                thread.start()
            try:
                root = Path(tmp)
                (root / "hosts").write_text(
                    "not-an-ip bad\n192.0.2.1\n" + "192.0.2.2 " + "x" * 1100 + " bad\n"
                    "192.0.2.5 hosts.fixture.test local-alias\n"
                    "192.0.2.6 many.fixture.test many\t  other # ignored\n"
                    "192.0.2.7 many.fixture.test many\n"
                    "2001:db8::6 many.fixture.test many"
                )
                (root / "networks").write_text(
                    "bad 300.4.3.2\nfixture 192.0.2.0  example\t documentation\n"
                    "abbreviated 10.0"
                )
                (root / "protocols").write_text(
                    "bad -1\nbad 256\nbad 1a\n" + "x" * 1100 + " bad 123\n"
                    "tcp 6 TCP\tstream # comment\nudp 17 UDP\nmax 255"
                )
                (root / "services").write_text(
                    "# ignored\nbad 65536/tcp\nbad 10/\nbad 9/tcp/udp\nbad -1/tcp\n"
                    + "x" * 1100 + " bad 123/tcp\n"
                    "fixture 1234/tcp fixture-alias\t  alt # ignored\n"
                    "datagram 1234/udp udp-alias\n"
                    "fixture 4321/udp alt\n"
                    "ceiling 65535/sctp"
                )
                (root / "resolv.conf").write_text(
                    "nameserver 127.0.0.1\nsearch fixture.test\noptions timeout:1 attempts:1\n"
                )
                env = dict(
                    os.environ,
                    NELIBC_TEST_DNS_PORT=str(port),
                    NELIBC_TEST_HOSTS=str(root / "hosts"),
                    NELIBC_TEST_PROTOCOLS=str(root / "protocols"),
                    NELIBC_TEST_NETWORKS=str(root / "networks"),
                    NELIBC_TEST_SERVICES=str(root / "services"),
                    NELIBC_TEST_RESOLV=str(root / "resolv.conf"),
                )
                subprocess.run(sys.argv[1:], env=env, check=True, timeout=20)
            finally:
                tcp.shutdown()
                udp.shutdown()
                for thread in threads:
                    thread.join()
            if unexpected_queries:
                raise RuntimeError(f"unexpected AI_ADDRCONFIG queries: {unexpected_queries}")


if __name__ == "__main__":
    main()
