# `airtllm_v3` Real-Silicon Inference Service (`hostgui_src/`)

Production streaming Chat WebUI + OpenAI-compatible HTTP API for **24-layer `LFM2.5-8B-A1B` (`4.88 GB` real weights + full `128,000`-vocab `500 MiB` BF16 embeddings + `64K` real KV cache)** running on AMD **XCZU11EG (F002)** (`300.12 MHz` MIG0/1 + `225.00 MHz` `clk_hp`).

## Components

| File | Location | Role |
|---|---|---|
| `embed_src/src/airtllm_lfm25_daemon.c` | F002 (`/tmp/lfm25_srv/airtllm_lfm25_daemon`) | Persistent zero-dep static `aarch64` C11 hardware daemon over `/dev/mem` (`Device-nGnRnE`-safe). Keeps `4.88 GB` weights + `500 MiB` full embeddings resident, supports `64K` KV, multi-turn KV/ShortConv prefix reuse, `M<=42` batch prefill, TopK-16 FP32 sampling (`temperature`/`top_p`/`top_k`/`repetition_penalty`), and 1-token abort. |
| `hostgui_src/airtllm_lfm25_server.py` | F002 (`0.0.0.0:18080`) | Zero-framework stdlib HTTP/SSE server + Rust `tokenizers` (`/data/chat/py312`) + LFM2.5 ChatML template + UTF-8 safe streaming detokenizer + Dark-Mode Chat WebUI + OpenAI `/v1/chat/completions`, `/v1/completions`, `/v1/models`, `/health`, `/api/status`, `/api/reset`, `/api/abort`. |
| `hostgui_src/airtllm_lan_proxy.py` | `<gateway-host>` (`0.0.0.0:18080`) | Zero-buffering (`TCP_NODELAY`) LAN/VPN reverse proxy forwarding `0.0.0.0:18080` -> `<board-ip>:18080` so browsers and OpenAI clients on LAN/VPN can connect directly. |
| `hostgui_src/accept_lfm25_service.py` | Any client host | End-to-end real-user acceptance suite (Health, WebUI HTML, Chinese SSE streaming, Python codegen, multi-turn KV/ShortConv prefix reuse memory recall, English `/v1/completions`). |

## Quick Usage

### 1. Browser WebUI
Open `http://<host>:18080/` in any modern browser.

### 2. `curl` (OpenAI-Compatible Streaming)
```bash
curl -N http://<host>:18080/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{
    "model": "LFM2.5-8B-A1B",
    "messages": [{"role": "user", "content": "你好，介绍一下你自己"}],
    "max_tokens": 256,
    "temperature": 0.2,
    "stream": true
  }'
```

### 3. Python (`openai` SDK)
```python
from openai import OpenAI

client = OpenAI(base_url="http://<host>:18080/v1", api_key="sk-airtllm")
stream = client.chat.completions.create(
    model="LFM2.5-8B-A1B",
    messages=[{"role": "user", "content": "解释一下 FPGA 并行流水线"}],
    temperature=0.2,
    max_tokens=256,
    stream=True,
)
for chunk in stream:
    print(chunk.choices[0].delta.content or "", end="", flush=True)
```

### 4. Third-Party Clients (Cherry Studio / ChatBox / NextChat / Cursor / Cline / Continue / Open WebUI)
- **Provider Type**: OpenAI Compatible
- **Base URL**: `http://<host>:18080/v1`
- **Model Name**: `LFM2.5-8B-A1B`
- **API Key**: `sk-airtllm` (any non-empty string)
