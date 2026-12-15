"""
mini_proxy.py - Kleine HTTP-proxy (ALLEEN voor de DevNet-sandbox, niet voor de cursus)

Waarom: in de DevNet CML-sandbox hebben lab-nodes geen internet. Deze proxy draait op
de pc/LABVM (die wel internet heeft). Via een SSH-tunnel (ssh -R 3128:...) kan de
CML-server er gebruik van maken voor apt, git, pip en docker pull.
Ondersteunt: CONNECT (https) en gewone http-aanvragen (bv. apt).
Altijd IPv4 (family=AF_INET): de pc heeft geen IPv6, anders wacht elke verbinding op een timeout.
Waar:  op de pc/LABVM
Start: python sandbox/mini_proxy.py      (luistert op 127.0.0.1:3128)
"""
import asyncio
import socket
from urllib.parse import urlsplit

LISTEN_HOST, LISTEN_PORT = "127.0.0.1", 3128


async def pipe(reader, writer):
    try:
        while data := await reader.read(65536):
            writer.write(data)
            await writer.drain()
    except Exception:
        pass
    finally:
        try:
            writer.close()
        except Exception:
            pass


async def handle(client_r, client_w):
    try:
        head = await client_r.readuntil(b"\r\n\r\n")
    except Exception:
        client_w.close()
        return
    lines = head.decode("latin-1").split("\r\n")
    method, target, version = lines[0].split(" ", 2)
    try:
        if method == "CONNECT":                       # https: tunnel openen
            host, port = target.rsplit(":", 1)
            up_r, up_w = await asyncio.open_connection(host, int(port), family=socket.AF_INET)
            client_w.write(b"HTTP/1.1 200 Connection established\r\n\r\n")
            await client_w.drain()
        else:                                         # gewone http (apt)
            u = urlsplit(target)
            up_r, up_w = await asyncio.open_connection(u.hostname, u.port or 80, family=socket.AF_INET)
            path = (u.path or "/") + (("?" + u.query) if u.query else "")
            headers = [h for h in lines[1:] if h and not h.lower().startswith(("proxy-connection", "connection"))]
            req = f"{method} {path} {version}\r\n" + "\r\n".join(headers) + "\r\nConnection: close\r\n\r\n"
            up_w.write(req.encode("latin-1"))
            await up_w.drain()
    except Exception as exc:
        client_w.write(f"HTTP/1.1 502 Bad Gateway\r\n\r\n{exc}\r\n".encode())
        client_w.close()
        return
    await asyncio.gather(pipe(client_r, up_w), pipe(up_r, client_w))


async def main():
    server = await asyncio.start_server(handle, LISTEN_HOST, LISTEN_PORT)
    print(f"mini_proxy luistert op {LISTEN_HOST}:{LISTEN_PORT}", flush=True)
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main())
