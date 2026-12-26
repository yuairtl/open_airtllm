#!/usr/bin/env python3
"""
start_f002_lfm25_service.py — One-click Cold-Boot & Service Launcher on Control Host.

Loads cached 24L LFM2.5-8B-A1B (4.88 GB weights + full 500 MiB 128K embeddings)
from local SSD to F002 (<board-ip>) over 1 Gbps RGMII-over-LVDS (~115 MB/s, ~48 s),
starts `airtllm_lfm25_server.py` on F002:18080, and runs the zero-buffering LAN proxy
on 0.0.0.0:18080 so browsers & OpenAI clients on LAN/VPN can connect immediately.
"""

from __future__ import annotations

import argparse
import os
import socket
import subprocess
import sys
import time


def ssh_f002(host: str, ssh_key: str, cmd: str, check: bool = True) -> subprocess.CompletedProcess:
    full = [
        "ssh",
        "-o", "StrictHostKeyChecking=no",
        "-o", "UserKnownHostsFile=/dev/null",
        "-o", "ConnectTimeout=10",
    ]
    if ssh_key:
        full.extend(["-i", ssh_key])
    full.extend([f"root@{host}", cmd])
    return subprocess.run(full, check=check, text=True)


def push_file_tcp(bind_ip: str, f002_ip: str, port: int, local_path: str) -> None:
    sz = os.path.getsize(local_path)
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_SNDBUF, 8 * 1024 * 1024)
    if bind_ip:
        s.bind((bind_ip, 0))
    s.settimeout(30)
    s.connect((f002_ip, port))
    t0 = time.monotonic()
    tot = 0
    with open(local_path, "rb") as f:
        while True:
            buf = f.read(4 * 1024 * 1024)
            if not buf:
                break
            s.sendall(buf)
            tot += len(buf)
    s.shutdown(socket.SHUT_WR)
    s.close()
    dt = max(time.monotonic() - t0, 1e-6)
    print(f"[CACHE-PUSH] {os.path.basename(local_path)}: {tot/1e6:.1f}/{sz/1e6:.1f} MB "
          f"in {dt:.2f}s ({tot/dt/1e6:.2f} MB/s)", flush=True)


def main() -> int:
    ap = argparse.ArgumentParser(description="One-click F002 LFM2.5-8B-A1B service launcher")
    ap.add_argument("--stage-dir", default="./stage")
    ap.add_argument("--f002-ip", default="192.168.1.10")
    ap.add_argument("--bind-ip", default="0.0.0.0")
    ap.add_argument("--port", type=int, default=18080)
    ap.add_argument("--ssh-key", default="", help="Optional SSH identity file for root@<f002-ip>")
    ap.add_argument("--skip-load", action="store_true", help="Skip 5.4 GB DDR/MIG reload (already loaded)")
    args = ap.parse_args()

    cache_dir = os.path.join(args.stage_dir, "lfm25_cache")
    if not args.skip_load:
        passes = [
            (19921, "--mode ddr --port 19921 --phys 0x0800000000 --bytes 1271267328",
             os.path.join(cache_dir, "ch2_modea.bin")),
            (19922, "--mode ddr --port 19922 --phys 0x084CCD8000 --bytes 524288000",
             os.path.join(cache_dir, "embed_tokens_bf16.bin")),
            (19923, "--mode boot-ch01 --port 19923 --total-lin-beats 59635656 --stage-off 0x4BCD8000 --stage-mb 16",
             os.path.join(cache_dir, "boot_ch01_modea.bin")),
        ]
        ssh_f002(args.f002_ip, args.ssh_key, "killall airtllm_f002_tcp_loader 2>/dev/null || true", check=False)
        for port, f002_args, path in passes:
            if not os.path.isfile(path):
                print(f"[ERROR] Missing cache file: {path}", file=sys.stderr)
                return 1
            ssh_f002(
                args.f002_ip,
                args.ssh_key,
                f"nohup /tmp/lfm25_srv/airtllm_f002_tcp_loader {f002_args} "
                f"</dev/null >/tmp/lfm25_srv/load_{port}.log 2>&1 &",
            )
            time.sleep(1.0)
            push_file_tcp(args.bind_ip, args.f002_ip, port, path)
            time.sleep(0.8)
            ssh_f002(args.f002_ip, args.ssh_key, f"cat /tmp/lfm25_srv/load_{port}.log")

    # Restart board server
    ssh_f002(
        args.f002_ip,
        args.ssh_key,
        "killall python3 airtllm_lfm25_daemon 2>/dev/null || true; sleep 0.8; "
        "rm -f /tmp/lfm25_srv/server.log; "
        "PYTHONPATH=/data/chat/py312 LD_LIBRARY_PATH=/data/chat/py312/lib "
        "nohup python3 -u /tmp/lfm25_srv/airtllm_lfm25_server.py "
        "--daemon-bin /tmp/lfm25_srv/airtllm_lfm25_daemon "
        "--pack-dir /tmp/lfm25_srv "
        "--tokenizer /tmp/lfm25_srv/tokenizer.json "
        f"--host 0.0.0.0 --port {args.port} "
        "--ddr-base 0x0800000000 --ddr-size 0x80000000 --clk-hp 225.0 "
        "--preloaded-ch2 --preloaded-emb --skip-boot "
        "</dev/null >/tmp/lfm25_srv/server.log 2>&1 &",
    )
    time.sleep(2.5)
    ssh_f002(args.f002_ip, args.ssh_key, "cat /tmp/lfm25_srv/server.log")
    print(f"\n[READY] F002 server live at http://{args.f002_ip}:{args.port}/", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
