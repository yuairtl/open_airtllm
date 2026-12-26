#!/usr/bin/env python3
"""
accept_lfm25_service.py — Real-user end-to-end acceptance suite for the live
ZU11EG airtllm_v3 LFM2.5-8B-A1B WebUI & OpenAI-compatible HTTP service.

Zero third-party dependencies (stdlib urllib/json only).
"""

from __future__ import annotations

import argparse
import json
import sys
import time
import urllib.request


def http_get(url: str, timeout: float = 15.0) -> tuple[int, str]:
    req = urllib.request.Request(url, method="GET")
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.status, resp.read().decode("utf-8", errors="replace")


def http_post_json(url: str, payload: dict, timeout: float = 120.0) -> dict:
    data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=data,
        headers={"Content-Type": "application/json", "Authorization": "Bearer sk-airtllm"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def http_post_sse(url: str, payload: dict, timeout: float = 120.0) -> tuple[str, dict, float, int]:
    data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=data,
        headers={"Content-Type": "application/json", "Authorization": "Bearer sk-airtllm"},
        method="POST",
    )
    t0 = time.monotonic()
    first_chunk_ms = 0.0
    pieces: list[str] = []
    final_timings: dict = {}
    chunks = 0
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        for raw_line in resp:
            line = raw_line.decode("utf-8", errors="replace").strip()
            if not line.startswith("data: "):
                continue
            body = line[6:].strip()
            if body == "[DONE]":
                break
            obj = json.loads(body)
            delta = obj.get("choices", [{}])[0].get("delta", {}).get("content", "")
            if delta:
                if chunks == 0:
                    first_chunk_ms = (time.monotonic() - t0) * 1000.0
                pieces.append(delta)
                chunks += 1
            if obj.get("timings", {}).get("done"):
                final_timings = obj["timings"]
    return "".join(pieces), final_timings, first_chunk_ms, chunks


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base-url", default="http://127.0.0.1:18080")
    args = ap.parse_args()
    base = args.base_url.rstrip("/")

    print("=" * 72)
    print(f"  ZU11EG airtllm_v3 LFM2.5-8B-A1B Real-User Acceptance ({base})")
    print("=" * 72)

    # 1. Health + Models + WebUI HTML
    st_code, health_raw = http_get(f"{base}/health")
    health = json.loads(health_raw)
    assert st_code == 200 and health.get("ok"), f"Health failed: {health}"
    print(f"[1/6] /health OK: model={health['model']} mode={health['mode']} "
          f"max_ctx={health['max_ctx']} ver={health['version']} "
          f"MIG={health['mig0_calib']}/{health['mig1_calib']} clk={health['clk_hp_mhz']}MHz")

    st_code, models_raw = http_get(f"{base}/v1/models")
    models = json.loads(models_raw)
    assert st_code == 200 and models["data"][0]["id"] == "LFM2.5-8B-A1B"
    st_code, html = http_get(f"{base}/")
    assert st_code == 200 and "LFM2.5-8B-A1B" in html and "/v1/chat/completions" in html
    print(f"[2/6] /v1/models + WebUI HTML ({len(html)} bytes) OK")

    # Reset before tests
    http_post_json(f"{base}/api/reset", {})

    # 2. Chinese Streaming Chat (SSE with <think> reasoning)
    print("\n[3/6] Test 1: 中文流式问答 (SSE stream=True, temp=0.2, 深度思考) ...")
    txt1, t1, first_ms, n_chunks = http_post_sse(
        f"{base}/v1/chat/completions",
        {
            "model": "LFM2.5-8B-A1B",
            "messages": [
                {"role": "system", "content": "请用简洁清晰的中文回答。"},
                {"role": "user", "content": "请简明介绍一下混合专家模型（MoE）的核心优势。"},
            ],
            "max_tokens": 768,
            "temperature": 0.2,
            "repetition_penalty": 1.05,
            "stream": True,
        },
    )
    assert "\ufffd" not in txt1, f"UTF-8 garble detected in streaming output: {txt1!r}"
    ans1 = txt1.split("</think>")[-1].strip() if "</think>" in txt1 else txt1.strip()
    assert len(ans1) > 20, f"Empty final answer: {txt1!r}"
    print(f"  chunks={n_chunks} client_first_tok={first_ms:.1f}ms | "
          f"HW TTFT={t1.get('ttft_ms',0):.1f}ms Prefill={t1.get('prefill_tok_s',0):.1f}tok/s "
          f"Decode={t1.get('decode_tok_s',0):.1f}tok/s ({t1.get('completion_tokens',0)} tok)")
    print(f"  Final Answer:\n{ans1}\n")

    # 3. Code Generation (Non-streaming JSON, enable_thinking=False fast mode)
    print("[4/6] Test 2: Python 代码编写 (stream=False, temp=0.0, Fast Direct模式) ...")
    res2 = http_post_json(
        f"{base}/v1/chat/completions",
        {
            "model": "LFM2.5-8B-A1B",
            "messages": [
                {"role": "user", "content": "写一个简短的 Python 函数用迭代法计算斐波那契数列第 n 项，并说明时间和空间复杂度。"},
            ],
            "max_tokens": 512,
            "temperature": 0.0,
            "enable_thinking": False,
            "stream": False,
        },
    )
    txt2 = res2["choices"][0]["message"]["content"]
    t2 = res2["timings"]
    assert "def " in txt2, f"Expected Python function, got: {txt2!r}"
    print(f"  HW TTFT={t2['ttft_ms']:.1f}ms Prefill={t2['prefill_tok_s']:.1f}tok/s "
          f"Decode={t2['decode_tok_s']:.1f}tok/s ({res2['usage']['completion_tokens']} tok)")
    print(f"  Reply:\n{txt2.strip()}\n")

    # 4. Multi-Turn Chat with Hardware KV + ShortConv Prefix Reuse!
    print("[5/6] Test 3: 多轮对话记忆 + 硬件 KV/ShortConv 前缀复用实测 ...")
    http_post_json(f"{base}/api/reset", {})
    msgs = [
        {"role": "system", "content": "你是一个严谨的中文助手，请简洁直接回答。"},
        {"role": "user", "content": "我叫老张，我正在用 AMD XCZU11EG FPGA 跑 LFM2.5 大模型。请记住我的名字和芯片型号，回复收到即可。"},
    ]
    r_m1 = http_post_json(
        f"{base}/v1/chat/completions",
        {"model": "LFM2.5-8B-A1B", "messages": msgs, "max_tokens": 128, "temperature": 0.0, "enable_thinking": False, "stream": False},
    )
    a1 = r_m1["choices"][0]["message"]["content"]
    tm1 = r_m1["timings"]
    print(f"  Turn 1 (cached={tm1['cached_tokens']}/{r_m1['usage']['prompt_tokens']}): {a1.strip()!r}")

    msgs.append({"role": "assistant", "content": a1})
    msgs.append({"role": "user", "content": "请问我叫什么名字？我用的是什么芯片？"})
    r_m2 = http_post_json(
        f"{base}/v1/chat/completions",
        {"model": "LFM2.5-8B-A1B", "messages": msgs, "max_tokens": 128, "temperature": 0.0, "enable_thinking": False, "stream": False},
    )
    a2 = r_m2["choices"][0]["message"]["content"]
    tm2 = r_m2["timings"]
    print(f"  Turn 2 (cached={tm2['cached_tokens']}/{r_m2['usage']['prompt_tokens']}, "
          f"TTFT={tm2['ttft_ms']:.1f}ms, Decode={tm2['decode_tok_s']:.1f}tok/s): {a2.strip()!r}")
    assert tm2["cached_tokens"] > 0, f"Expected multi-turn prefix cache hit > 0, got {tm2}"
    assert ("老张" in a2) and ("ZU11EG" in a2.upper()), f"Multi-turn memory recall failed: {a2!r}"

    # 5. Logical Reasoning + /v1/completions API
    print("\n[6/6] Test 4: 逻辑推理（蜗牛爬井）+ /v1/completions 兼容接口 ...")
    r_logic = http_post_json(
        f"{base}/v1/chat/completions",
        {
            "model": "LFM2.5-8B-A1B",
            "messages": [{"role": "user", "content": "一只蜗牛白天爬3米，晚上滑下2米，井深10米，第几天能爬出井口？直接给出简要推理和最终答案。"}],
            "max_tokens": 768,
            "temperature": 0.0,
            "enable_thinking": True,
            "stream": False,
        },
    )
    l_raw = r_logic["choices"][0]["message"]["content"]
    l_ans = l_raw.split("</think>")[-1].strip() if "</think>" in l_raw else l_raw.strip()
    tl = r_logic["timings"]
    print(f"  Reasoning (TTFT={tl['ttft_ms']:.1f}ms, Decode={tl['decode_tok_s']:.1f}tok/s, {r_logic['usage']['completion_tokens']} tok):\n  {l_ans}")
    assert "8" in l_ans or "八" in l_ans, f"Expected Day 8 in reasoning answer, got: {l_raw!r}"

    r_c = http_post_json(
        f"{base}/v1/completions",
        {
            "model": "LFM2.5-8B-A1B",
            "prompt": "The capital of France is",
            "max_tokens": 16,
            "temperature": 0.0,
            "stream": False,
        },
    )
    ct = r_c["choices"][0]["text"]
    tc = r_c["timings"]
    print(f"  /v1/completions: 'The capital of France is' -> {ct!r} "
          f"(Decode={tc['decode_tok_s']:.1f} tok/s)")
    assert "Paris" in ct, f"Expected Paris, got {ct!r}"

    # Leave board clean for user
    http_post_json(f"{base}/api/reset", {})
    print("\n" + "=" * 72)
    print("  [PASS] ALL 6 REAL-USER ACCEPTANCE TESTS PASSED ON F002 REAL SILICON!")
    print("=" * 72)
    return 0


if __name__ == "__main__":
    sys.exit(main())
