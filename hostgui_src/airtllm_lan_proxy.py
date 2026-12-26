#!/usr/bin/env python3
"""
airtllm_lan_proxy.py — Zero-buffering TCP/HTTP reverse proxy forwarding
LAN/VPN host port (e.g. 0.0.0.0:18080) -> F002 ZU11EG board (<board-ip>:18080).

Uses TCP_NODELAY on both sockets so SSE token-by-token streaming has < 1 ms latency.
"""

from __future__ import annotations

import argparse
import socket
import threading


def _pipe(src: socket.socket, dst: socket.socket) -> None:
    try:
        while True:
            data = src.recv(65536)
            if not data:
                break
            dst.sendall(data)
    except OSError:
        pass
    finally:
        try:
            dst.shutdown(socket.SHUT_WR)
        except OSError:
            pass


def _handle(
    client: socket.socket,
    upstream_host: str,
    upstream_port: int,
    source_host: str = "",
) -> None:
    upstream = None
    try:
        client.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        client.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
        client.settimeout(None)
        src_addr = (source_host, 0) if source_host else None
        upstream = socket.create_connection(
            (upstream_host, upstream_port),
            timeout=10,
            source_address=src_addr,
        )
        upstream.settimeout(None)
        upstream.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        upstream.setsockopt(socket.SOL_SOCKET, socket.SO_KEEPALIVE, 1)
        t1 = threading.Thread(target=_pipe, args=(client, upstream), daemon=True)
        t2 = threading.Thread(target=_pipe, args=(upstream, client), daemon=True)
        t1.start()
        t2.start()
        t1.join()
        t2.join()
    except OSError as exc:
        print(f"[AIRTLLM-PROXY][WARN] upstream {upstream_host}:{upstream_port} err: {exc}", flush=True)
    finally:
        try:
            client.close()
        except OSError:
            pass
        if upstream is not None:
            try:
                upstream.close()
            except OSError:
                pass


def main() -> None:
    ap = argparse.ArgumentParser(description="TCP proxy for F002 airtllm_v3 service")
    ap.add_argument("--listen-host", default="0.0.0.0")
    ap.add_argument("--listen-port", type=int, default=18080)
    ap.add_argument("--upstream-host", default="127.0.0.1")
    ap.add_argument("--upstream-port", type=int, default=18080)
    ap.add_argument("--source-host", default="", help="Optional local source IP for upstream NIC pinning")
    args = ap.parse_args()

    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind((args.listen_host, args.listen_port))
    srv.listen(64)
    print(
        f"[AIRTLLM-PROXY] {args.listen_host}:{args.listen_port} -> "
        f"{args.upstream_host}:{args.upstream_port}"
        + (f" (src={args.source_host})" if args.source_host else ""),
        flush=True,
    )
    try:
        while True:
            conn, _ = srv.accept()
            threading.Thread(
                target=_handle,
                args=(conn, args.upstream_host, args.upstream_port, args.source_host),
                daemon=True,
            ).start()
    except KeyboardInterrupt:
        pass
    finally:
        srv.close()


if __name__ == "__main__":
    main()
