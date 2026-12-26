#!/usr/bin/env python3
"""
airtllm_lfm25_server.py — Production Streaming Chat WebUI & OpenAI-Compatible API
for AMD XCZU11EG (F002) airtllm_v3 24L LFM2.5-8B-A1B (4.88 GB Real Silicon).

Zero third-party web framework dependencies (stdlib http.server + threading).
Uses HuggingFace Rust `tokenizers` (auto-adds /data/chat/py312 on F002).

Endpoints:
  GET  /                    - Dark-mode Streaming Chat WebUI + Hardware HUD + API Guide
  GET  /health              - Health check + hardware telemetry
  GET  /api/status          - Live hardware CSR/MIG/ctx telemetry
  POST /api/reset           - Reset KV cache & ShortConv state
  POST /api/abort           - Abort active generation immediately
  GET  /v1/models           - OpenAI-compatible model list
  POST /v1/chat/completions - OpenAI-compatible chat completions (SSE stream & JSON)
  POST /v1/completions      - OpenAI-compatible text completions (SSE stream & JSON)
"""

from __future__ import annotations

import argparse
import http.server
import json
import os
import socketserver
import subprocess
import sys
import threading
import time
import urllib.parse

# Auto-include F002 /data/chat/py312 for Rust `tokenizers` when running on board.
for extra_site in ("/data/chat/py312",):
    if os.path.isdir(extra_site) and extra_site not in sys.path:
        sys.path.insert(0, extra_site)


INDEX_HTML = r"""<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8"/>
<meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>ZU11EG airtllm_v3 — LFM2.5-8B-A1B 实硅推理服务</title>
<style>
  :root {
    --bg:#0b0f17; --panel:#121826; --card:#171f30; --fg:#e6edf7;
    --muted:#8b9bb4; --acc:#4ea1ff; --ok:#35d07f; --warn:#f7b955; --err:#ff6b6b; --bd:#263248;
  }
  * { box-sizing:border-box; }
  body { margin:0; font-family:system-ui,-apple-system,"Segoe UI",Roboto,"PingFang SC","Microsoft YaHei",sans-serif;
         background:var(--bg); color:var(--fg); display:flex; flex-direction:column; height:100vh; }
  header { padding:10px 18px; background:var(--panel); border-bottom:1px solid var(--bd);
           display:flex; justify-content:space-between; align-items:center; flex-wrap:wrap; gap:10px; }
  .brand { display:flex; align-items:center; gap:10px; }
  .dot { width:10px; height:10px; border-radius:50%; background:var(--ok); box-shadow:0 0 8px var(--ok); }
  .title { font-weight:700; font-size:15px; }
  .sub { font-size:12px; color:var(--muted); }
  .hud { display:flex; gap:14px; flex-wrap:wrap; font-size:12px; color:var(--muted); font-family:ui-monospace,SFMono-Regular,Consolas,monospace; }
  .hud b { color:var(--ok); }
  .hud .warn { color:var(--warn); }
  .main { flex:1; display:flex; min-height:0; }
  aside { width:270px; background:var(--panel); border-right:1px solid var(--bd); padding:14px;
          display:flex; flex-direction:column; gap:12px; overflow-y:auto; }
  @media (max-width:860px){ aside { display:none; } }
  .sec-title { font-size:11px; text-transform:uppercase; letter-spacing:.08em; color:var(--muted); margin-bottom:4px; }
  label { display:flex; justify-content:space-between; font-size:12px; color:var(--muted); margin-bottom:4px; }
  label span { color:var(--fg); font-family:ui-monospace,monospace; }
  input[type=range] { width:100%; accent-color:var(--acc); }
  .sysbox { width:100%; background:var(--bg); color:var(--fg); border:1px solid var(--bd); border-radius:8px;
            padding:8px; font-size:12px; resize:vertical; min-height:68px; font-family:inherit; }
  .preset-btn { width:100%; text-align:left; background:var(--card); color:var(--fg); border:1px solid var(--bd);
                border-radius:8px; padding:7px 10px; font-size:12px; cursor:pointer; margin-bottom:6px; transition:.15s; }
  .preset-btn:hover { border-color:var(--acc); background:#1c2740; }
  .api-box { background:var(--bg); border:1px solid var(--bd); border-radius:8px; padding:8px;
             font-size:11px; color:var(--muted); font-family:ui-monospace,monospace; line-height:1.45; word-break:break-all; }
  .chat-col { flex:1; display:flex; flex-direction:column; min-width:0; }
  #chat { flex:1; overflow-y:auto; padding:18px 20px; display:flex; flex-direction:column; gap:14px;
          max-width:960px; width:100%; margin:0 auto; }
  .msg-wrap { display:flex; flex-direction:column; gap:4px; }
  .msg-wrap.user { align-items:flex-end; }
  .msg-wrap.bot  { align-items:flex-start; }
  .msg { padding:11px 15px; border-radius:12px; line-height:1.65; white-space:pre-wrap; word-break:break-word; font-size:14px; }
  .user .msg { background:#1d4ed833; border:1px solid #3b82f666; max-width:82%; }
  .bot  .msg { background:var(--card); border:1px solid var(--bd); max-width:92%; }
  .think-box { background:#0f1624; border:1px dashed #334155; border-radius:8px; padding:8px 10px;
               margin-bottom:8px; font-size:12px; color:#94a3b8; }
  .think-box summary { cursor:pointer; color:#7dd3fc; font-weight:600; user-select:none; }
  .think-body { margin-top:6px; white-space:pre-wrap; line-height:1.5; }
  .answer-body { white-space:pre-wrap; }
  .chk-row { display:flex; align-items:center; gap:8px; font-size:12px; color:var(--fg); margin-top:6px; cursor:pointer; }
  .meta { font-size:11px; color:var(--muted); font-family:ui-monospace,monospace; padding:0 4px; }
  footer { padding:12px 18px; background:var(--panel); border-top:1px solid var(--bd); }
  .bar { max-width:960px; margin:0 auto; display:flex; gap:10px; align-items:flex-end; }
  #inp { flex:1; background:var(--bg); color:var(--fg); border:1px solid var(--bd); border-radius:10px;
         padding:10px 12px; font-size:14px; resize:none; min-height:46px; max-height:160px; font-family:inherit; }
  #inp:focus { outline:none; border-color:var(--acc); }
  .btn { border:none; border-radius:10px; padding:0 16px; height:44px; font-weight:600; cursor:pointer; font-size:13px; }
  .btn-send { background:var(--acc); color:#07101f; }
  .btn-stop { background:var(--err); color:#fff; display:none; }
  .btn-clear { background:var(--card); color:var(--fg); border:1px solid var(--bd); }
  .btn:disabled { opacity:.45; cursor:default; }
</style>
</head>
<body>
<header>
  <div class="brand">
    <div class="dot" id="dot"></div>
    <div>
      <div class="title">ZU11EG airtllm_v3 · <span id="model">LFM2.5-8B-A1B</span></div>
      <div class="sub" id="hwinfo">AMD XCZU11EG 实硅 (300.12M MIG0/1 + 225M clk_hp · 4.88 GB 真权重 · 64K KV)</div>
    </div>
  </div>
  <div class="hud">
    <span>TTFT: <b id="h_ttft">--</b> ms</span>
    <span>Prefill: <b id="h_pf">--</b> tok/s</span>
    <span>Decode: <b id="h_dec">--</b> tok/s</span>
    <span>KV命中: <b id="h_hit">--</b></span>
    <span>Ctx: <b id="h_ctx">0</b>/<span id="h_maxctx">65536</span></span>
    <span>MIG: <b id="h_mig">--</b></span>
  </div>
</header>

<div class="main">
  <aside>
    <div>
      <div class="sec-title">推理参数</div>
      <label>Temperature <span id="v_temp">0.20</span></label>
      <input id="p_temp" type="range" min="0" max="1.2" step="0.05" value="0.20"/>
      <label>Max Tokens <span id="v_max">1024</span></label>
      <input id="p_max" type="range" min="64" max="4096" step="64" value="1024"/>
      <label>Repetition Penalty <span id="v_rep">1.05</span></label>
      <input id="p_rep" type="range" min="1.00" max="1.30" step="0.01" value="1.05"/>
      <label class="chk-row"><input id="p_think" type="checkbox" checked/> 启用深度思考 (&lt;think&gt;)</label>
    </div>
    <div>
      <div class="sec-title">System Prompt</div>
      <textarea id="sys" class="sysbox">You are LFM2.5-8B-A1B running on an AMD ZU11EG FPGA accelerator. Be concise, accurate, and helpful.</textarea>
    </div>
    <div>
      <div class="sec-title">真实场景一键验收</div>
      <button class="preset-btn" onclick="usePreset('请用中文简明介绍一下你自己，并说明 MoE 混合架构的优势。')">1. 中文问答 · 架构简介</button>
      <button class="preset-btn" onclick="usePreset('写一个 Python 函数实现带超时的快速排序，并给出时间复杂度分析。')">2. 代码编写 · Python 快排</button>
      <button class="preset-btn" onclick="usePreset('如果一只蜗牛白天向上爬3米，晚上滑下2米，井深10米，它第几天能爬出井口？请一步步推理。')">3. 逻辑推理 · 蜗牛爬井</button>
      <button class="preset-btn" onclick="usePreset('把上面那道题的井深改成 20 米，答案是多少？')">4. 多轮追问 · KV 复用验证</button>
    </div>
    <div>
      <div class="sec-title">OpenAI 兼容 API 接入</div>
      <div class="api-box" id="apibox">Base URL: http://&lt;host&gt;:18080/v1<br>Model: LFM2.5-8B-A1B<br>API Key: sk-airtllm (任意值)</div>
    </div>
  </aside>

  <div class="chat-col">
    <div id="chat"></div>
    <footer>
      <div class="bar">
        <button class="btn btn-clear" id="clear" title="清空对话与硬件 KV/ShortConv 状态">新对话</button>
        <textarea id="inp" placeholder="输入问题（Enter 发送，Shift+Enter 换行）..."></textarea>
        <button class="btn btn-stop" id="stop">停止</button>
        <button class="btn btn-send" id="send">发送</button>
      </div>
    </footer>
  </div>
</div>

<script>
const chat = document.getElementById('chat');
const inp = document.getElementById('inp');
const btnSend = document.getElementById('send');
const btnStop = document.getElementById('stop');
const btnClear = document.getElementById('clear');
const pTemp = document.getElementById('p_temp');
const pMax = document.getElementById('p_max');
const pRep = document.getElementById('p_rep');
const pThink = document.getElementById('p_think');
const sysEl = document.getElementById('sys');

let history = [];
let controller = null;

document.getElementById('apibox').innerHTML =
  `Base URL: ${location.origin}/v1<br>Model: LFM2.5-8B-A1B<br>API Key: sk-airtllm`;

pTemp.oninput = () => document.getElementById('v_temp').textContent = Number(pTemp.value).toFixed(2);
pMax.oninput  = () => document.getElementById('v_max').textContent = pMax.value;
pRep.oninput  = () => document.getElementById('v_rep').textContent = Number(pRep.value).toFixed(2);

function usePreset(text) {
  if (controller) return;
  inp.value = text;
  sendMsg();
}

function renderBotText(box, raw) {
  const sIdx = raw.indexOf('<think>');
  if (sIdx !== -1) {
    const eIdx = raw.indexOf('</think>', sIdx + 7);
    const thinkTxt = eIdx !== -1 ? raw.slice(sIdx + 7, eIdx).trim() : raw.slice(sIdx + 7).trim();
    const ansTxt = eIdx !== -1 ? raw.slice(eIdx + 8).trimStart() : '';
    const isThinking = eIdx === -1;
    let det = box.querySelector('details.think-box');
    if (!det) {
      box.textContent = '';
      det = document.createElement('details');
      det.className = 'think-box';
      det.open = true;
      const sum = document.createElement('summary');
      const tb = document.createElement('div');
      tb.className = 'think-body';
      det.appendChild(sum);
      det.appendChild(tb);
      box.appendChild(det);
    }
    const sum = det.querySelector('summary');
    const tb = det.querySelector('.think-body');
    sum.textContent = isThinking ? '思考中 (<think>)...' : '已展开/收起思考过程 (<think>)';
    tb.textContent = thinkTxt;
    if (!isThinking && !det.dataset.autoClosed) {
      det.open = false;
      det.dataset.autoClosed = '1';
    }
    let ab = box.querySelector('.answer-body');
    if (ansTxt) {
      if (!ab) {
        ab = document.createElement('div');
        ab.className = 'answer-body';
        box.appendChild(ab);
      }
      ab.textContent = ansTxt;
    }
  } else {
    box.textContent = raw;
  }
}

function addMsg(role, text) {
  const wrap = document.createElement('div');
  wrap.className = 'msg-wrap ' + (role === 'user' ? 'user' : 'bot');
  const box = document.createElement('div');
  box.className = 'msg';
  box.textContent = text;
  const meta = document.createElement('div');
  meta.className = 'meta';
  wrap.appendChild(box);
  wrap.appendChild(meta);
  chat.appendChild(wrap);
  chat.scrollTop = chat.scrollHeight;
  return { box, meta };
}

async function refreshStatus() {
  try {
    const r = await fetch('/api/status').then(x => x.json());
    document.getElementById('model').textContent = r.model || 'LFM2.5-8B-A1B';
    document.getElementById('h_ctx').textContent = r.ctx_len ?? 0;
    document.getElementById('h_maxctx').textContent = r.max_ctx ?? 65536;
    document.getElementById('h_mig').textContent = `${r.mig0_calib}/${r.mig1_calib}`;
    document.getElementById('dot').style.background = r.ok ? 'var(--ok)' : 'var(--err)';
  } catch (e) {
    document.getElementById('dot').style.background = 'var(--err)';
  }
}
refreshStatus();

btnClear.onclick = async () => {
  if (controller) {
    try { await fetch('/api/abort', { method: 'POST' }); } catch (e) {}
    controller.abort();
  }
  history = [];
  chat.innerHTML = '';
  try { await fetch('/api/reset', { method: 'POST' }); } catch (e) {}
  document.getElementById('h_ctx').textContent = '0';
  document.getElementById('h_hit').textContent = '0';
  inp.focus();
};

btnStop.onclick = async () => {
  try { await fetch('/api/abort', { method: 'POST' }); } catch (e) {}
  if (controller) controller.abort();
};

function setPresetDisabled(disabled) {
  document.querySelectorAll('.preset-btn').forEach(b => { b.disabled = disabled; });
}

async function sendMsg() {
  if (controller) return;
  const text = inp.value.trim();
  if (!text) return;
  inp.value = '';
  btnSend.disabled = true;
  setPresetDisabled(true);
  btnStop.style.display = 'inline-block';

  history.push({ role: 'user', content: text });
  addMsg('user', text);
  const bot = addMsg('bot', '');
  let reply = '';
  controller = new AbortController();

  const messages = [];
  const sys = sysEl.value.trim();
  if (sys) messages.push({ role: 'system', content: sys });
  for (const m of history) messages.push(m);

  try {
    const resp = await fetch('/v1/chat/completions', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      signal: controller.signal,
      body: JSON.stringify({
        model: 'LFM2.5-8B-A1B',
        messages,
        max_tokens: Number(pMax.value),
        temperature: Number(pTemp.value),
        repetition_penalty: Number(pRep.value),
        top_p: 0.9,
        enable_thinking: pThink.checked,
        stream: true
      })
    });
    if (!resp.ok) {
      const errTxt = await resp.text().catch(() => '');
      throw new Error(`HTTP ${resp.status} ${errTxt.slice(0, 200)}`);
    }
    const reader = resp.body.getReader();
    const dec = new TextDecoder();
    let buf = '';
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      buf += dec.decode(value, { stream: true });
      const lines = buf.split('\n');
      buf = lines.pop() || '';
      for (const line of lines) {
        if (!line.startsWith('data: ')) continue;
        const payload = line.slice(6).trim();
        if (!payload || payload === '[DONE]') continue;
        try {
          const obj = JSON.parse(payload);
          if (obj.error) {
            throw new Error(obj.error.message || JSON.stringify(obj.error));
          }
          const delta = obj.choices?.[0]?.delta?.content;
          if (delta) {
            reply += delta;
            renderBotText(bot.box, reply);
            chat.scrollTop = chat.scrollHeight;
          }
          if (obj.timings) {
            const t = obj.timings;
            if (t.decode_tok_s) document.getElementById('h_dec').textContent = t.decode_tok_s.toFixed(1);
            if (t.prefill_tok_s) document.getElementById('h_pf').textContent = t.prefill_tok_s.toFixed(1);
            if (t.ttft_ms != null) document.getElementById('h_ttft').textContent = t.ttft_ms.toFixed(0);
            if (t.cached_tokens != null) document.getElementById('h_hit').textContent = `${t.cached_tokens}/${t.prompt_tokens}`;
            if (t.ctx_len != null) document.getElementById('h_ctx').textContent = t.ctx_len;
            if (t.done) {
              bot.meta.textContent = `TTFT ${t.ttft_ms.toFixed(0)} ms · Prefill ${t.prefill_tok_s.toFixed(1)} tok/s · Decode ${t.decode_tok_s.toFixed(1)} tok/s · ${t.completion_tokens} tok (KV命中 ${t.cached_tokens}/${t.prompt_tokens})`;
            }
          }
        } catch (parseErr) {
          if (parseErr instanceof Error && !parseErr.message.includes('JSON')) throw parseErr;
        }
      }
    }
    if (reply) history.push({ role: 'assistant', content: reply });
  } catch (e) {
    if (e.name !== 'AbortError') {
      bot.box.textContent += `\n[请求异常: ${e.message}]`;
    } else if (reply) {
      history.push({ role: 'assistant', content: reply });
    }
  } finally {
    controller = null;
    btnSend.disabled = false;
    setPresetDisabled(false);
    btnStop.style.display = 'none';
    refreshStatus();
    inp.focus();
  }
}

btnSend.onclick = sendMsg;
inp.addEventListener('keydown', e => {
  if (e.key === 'Enter' && !e.shiftKey) {
    e.preventDefault();
    sendMsg();
  }
});
</script>
</body>
</html>
"""


class LfmTokenizer:
    """HuggingFace Rust `tokenizers` wrapper with UTF-8 safe incremental streaming decode."""

    def __init__(self, tok_path: str):
        from tokenizers import Tokenizer  # type: ignore

        self.tok = Tokenizer.from_file(tok_path)
        self.bos_id = self.tok.token_to_id("<|startoftext|>") or 124894
        self.im_start_id = self.tok.token_to_id("<|im_start|>") or 124899
        self.im_end_id = self.tok.token_to_id("<|im_end|>") or 124900

    def format_chat(self, messages: list[dict], add_generation_prompt: bool = True,
                    enable_thinking: bool = True) -> str:
        """Exact LFM2.5-8B-A1B ChatML template matching chat_template.jinja."""
        parts = ["<|startoftext|>"]
        msgs = list(messages)
        if msgs and isinstance(msgs[0], dict) and msgs[0].get("role") == "system":
            sys_txt = self._parse_content(msgs[0].get("content", ""))
            if sys_txt:
                parts.append(f"<|im_start|>system\n{sys_txt}<|im_end|>\n")
            msgs = msgs[1:]
        for m in msgs:
            if not isinstance(m, dict):
                continue
            role = m.get("role", "user")
            content = self._parse_content(m.get("content", ""))
            if role == "assistant" and not enable_thinking and not content.startswith("<think>"):
                parts.append(f"<|im_start|>assistant\n<think>\n</think>\n{content}<|im_end|>\n")
            else:
                parts.append(f"<|im_start|>{role}\n{content}<|im_end|>\n")
        if add_generation_prompt:
            if enable_thinking:
                parts.append("<|im_start|>assistant\n")
            else:
                parts.append("<|im_start|>assistant\n<think>\n</think>\n")
        return "".join(parts)

    @staticmethod
    def _parse_content(content) -> str:
        if isinstance(content, str):
            return content
        if isinstance(content, list):
            out = []
            for item in content:
                if isinstance(item, dict) and item.get("type") == "text":
                    out.append(str(item.get("text", "")))
                else:
                    out.append(str(item))
            return "".join(out)
        return "" if content is None else str(content)

    def encode(self, text: str) -> list[int]:
        return list(self.tok.encode(text, add_special_tokens=False).ids)

    def decode(self, ids: list[int], skip_special_tokens: bool = True) -> str:
        return self.tok.decode(ids, skip_special_tokens=skip_special_tokens)


class DaemonBridge:
    """Serialized thread-safe bridge to persistent C11 `airtllm_lfm25_daemon`."""

    def __init__(self, cmd: list[str]):
        self.cmd = cmd
        self.lock = threading.Lock()
        self.stdin_lock = threading.Lock()
        self.state_lock = threading.Lock()
        self.proc = subprocess.Popen(
            cmd,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=None,
            text=True,
            bufsize=1,
        )
        assert self.proc.stdout is not None
        ready_line = self.proc.stdout.readline()
        if not ready_line:
            raise RuntimeError("airtllm_lfm25_daemon exited before ready handshake")
        self.ready_info = json.loads(ready_line)
        if self.ready_info.get("event") != "ready":
            raise RuntimeError(f"Unexpected daemon handshake: {self.ready_info}")
        self._cached_status: dict = {
            "event": "status",
            "ok": True,
            "busy": False,
            "model": self.ready_info.get("model", "LFM2.5-8B-A1B"),
            "mode": self.ready_info.get("mode", "silicon"),
            "max_ctx": int(self.ready_info.get("max_ctx", 65536)),
            "ctx_len": 0,
            "clk_hp_mhz": float(self.ready_info.get("clk_hp_mhz", 225.0)),
            "version": self.ready_info.get("version", "0x0"),
            "hw_caps": self.ready_info.get("hw_caps", "0x0"),
            "mig0_calib": int(self.ready_info.get("mig0_calib", 0)),
            "mig1_calib": int(self.ready_info.get("mig1_calib", 0)),
            "total_requests": 0,
            "total_gen_tokens": 0,
        }

    def _write_cmd(self, obj: dict) -> None:
        assert self.proc.stdin is not None
        line = json.dumps(obj, separators=(",", ":")) + "\n"
        with self.stdin_lock:
            self.proc.stdin.write(line)
            self.proc.stdin.flush()

    def status(self) -> dict:
        # Non-blocking status: return instant cached snapshot when hardware is busy generating.
        if not self.lock.acquire(blocking=False):
            with self.state_lock:
                snap = dict(self._cached_status)
                snap["busy"] = True
                return snap
        try:
            self._write_cmd({"cmd": "status"})
            assert self.proc.stdout is not None
            line = self.proc.stdout.readline()
            if not line:
                raise RuntimeError("daemon EOF on status")
            st = json.loads(line)
            st["busy"] = False
            with self.state_lock:
                self._cached_status.update(st)
            return st
        finally:
            self.lock.release()

    def reset(self) -> dict:
        with self.lock:
            self._write_cmd({"cmd": "reset"})
            assert self.proc.stdout is not None
            res = json.loads(self.proc.stdout.readline())
            with self.state_lock:
                self._cached_status["ctx_len"] = 0
                self._cached_status["busy"] = False
            return res

    def abort(self) -> None:
        # Sent without holding self.lock so it interrupts an active generate loop within 1 token (~24 ms).
        try:
            self._write_cmd({"cmd": "abort"})
        except OSError:
            pass

    def generate_stream(self, req: dict):
        with self.lock:
            with self.state_lock:
                self._cached_status["busy"] = True
            self._write_cmd(req)
            assert self.proc.stdout is not None
            finished = False
            try:
                while True:
                    line = self.proc.stdout.readline()
                    if not line:
                        finished = True
                        yield {"event": "error", "message": "daemon EOF"}
                        break
                    ev = json.loads(line)
                    etype = ev.get("event")
                    if etype == "prefill":
                        with self.state_lock:
                            self._cached_status["ctx_len"] = int(ev.get("ctx_len", self._cached_status["ctx_len"]))
                    elif etype == "token":
                        with self.state_lock:
                            self._cached_status["ctx_len"] = int(ev.get("pos", 0)) + 1
                            self._cached_status["total_gen_tokens"] += 1
                    elif etype in ("done", "error"):
                        finished = True
                        with self.state_lock:
                            if "ctx_len" in ev:
                                self._cached_status["ctx_len"] = int(ev["ctx_len"])
                            if etype == "done":
                                self._cached_status["total_requests"] += 1
                    yield ev
                    if finished:
                        break
            finally:
                # CRITICAL: if client disconnected / aborted early, abort daemon and drain
                # stdout through terminal "done"/"error" BEFORE releasing self.lock so pipe never desyncs!
                if not finished:
                    self.abort()
                    while True:
                        line = self.proc.stdout.readline()
                        if not line:
                            break
                        try:
                            ev = json.loads(line)
                            if ev.get("event") in ("done", "error"):
                                with self.state_lock:
                                    if "ctx_len" in ev:
                                        self._cached_status["ctx_len"] = int(ev["ctx_len"])
                                break
                        except Exception:
                            break
                with self.state_lock:
                    self._cached_status["busy"] = False

    def close(self) -> None:
        try:
            self._write_cmd({"cmd": "quit"})
            self.proc.wait(timeout=3)
        except Exception:
            self.proc.kill()


def make_handler(bridge: DaemonBridge, tok: LfmTokenizer):
    model_id = str(bridge.ready_info.get("model", "LFM2.5-8B-A1B"))

    class Handler(http.server.BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def log_message(self, fmt, *args):
            pass

        def _cors_headers(self):
            self.send_header("Access-Control-Allow-Origin", "*")
            self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type, Authorization")

        def _send_json(self, code: int, obj: dict):
            raw = json.dumps(obj, ensure_ascii=False).encode("utf-8")
            self.send_response(code)
            self._cors_headers()
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(raw)))
            self.send_header("Connection", "close")
            self.end_headers()
            self.close_connection = True
            self.wfile.write(raw)

        def do_OPTIONS(self):
            self.send_response(204)
            self._cors_headers()
            self.send_header("Content-Length", "0")
            self.send_header("Connection", "close")
            self.end_headers()
            self.close_connection = True

        def do_GET(self):
            path = urllib.parse.urlsplit(self.path).path
            if path in ("/", "/index.html"):
                raw = INDEX_HTML.encode("utf-8")
                self.send_response(200)
                self._cors_headers()
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Content-Length", str(len(raw)))
                self.send_header("Cache-Control", "no-store")
                self.send_header("Connection", "close")
                self.end_headers()
                self.close_connection = True
                self.wfile.write(raw)
            elif path in ("/health", "/api/status"):
                try:
                    st = bridge.status()
                    st["status"] = "ok"
                    self._send_json(200, st)
                except Exception as e:
                    self._send_json(500, {"ok": False, "error": str(e)})
            elif path == "/v1/models":
                self._send_json(200, {
                    "object": "list",
                    "data": [{
                        "id": model_id,
                        "object": "model",
                        "created": int(time.time()),
                        "owned_by": "airtllm-zu11eg",
                        "max_context_length": bridge.ready_info.get("max_ctx", 65536),
                    }],
                })
            else:
                self._send_json(404, {"error": {"message": f"Not found: {path}"}})

        def do_POST(self):
            path = urllib.parse.urlsplit(self.path).path
            n = int(self.headers.get("Content-Length", "0"))
            raw_body = self.rfile.read(n).decode("utf-8", errors="replace") if n > 0 else "{}"
            try:
                body = json.loads(raw_body or "{}")
            except Exception as e:
                self._send_json(400, {"error": {"message": f"Invalid JSON: {e}"}})
                return

            if path == "/api/reset":
                self._send_json(200, bridge.reset())
                return
            if path == "/api/abort":
                bridge.abort()
                self._send_json(200, {"ok": True})
                return
            if path == "/v1/chat/completions":
                self._handle_completion(body, is_chat=True)
                return
            if path == "/v1/completions":
                self._handle_completion(body, is_chat=False)
                return

            self._send_json(404, {"error": {"message": f"Not found: {path}"}})

        def _handle_completion(self, body: dict, is_chat: bool):
            if is_chat:
                msgs = body.get("messages", [])
                if not isinstance(msgs, list) or not msgs:
                    self._send_json(400, {"error": {"message": "messages must be a non-empty array"}})
                    return
                enable_thinking = bool(body.get("enable_thinking", True))
                prompt_text = tok.format_chat(msgs, add_generation_prompt=True, enable_thinking=enable_thinking)
            else:
                p = body.get("prompt", "")
                prompt_text = p[0] if isinstance(p, list) and p else str(p)
                if not prompt_text.startswith("<|startoftext|>"):
                    prompt_text = "<|startoftext|>" + prompt_text

            prompt_ids = tok.encode(prompt_text)
            if not prompt_ids:
                prompt_ids = [tok.bos_id]

            max_tokens = int(body.get("max_tokens") or body.get("max_completion_tokens") or 512)
            max_tokens = max(1, min(max_tokens, 4096))
            temperature = float(body.get("temperature", 0.2))
            top_p = float(body.get("top_p", 0.9))
            top_k = int(body.get("top_k", 16))
            default_rep = 1.0 if temperature <= 0.001 else 1.05
            rep_pen = float(body.get("repetition_penalty", default_rep))
            stream = bool(body.get("stream", False))
            reuse_prefix = bool(body.get("reuse_prefix", True))

            user_stops = body.get("stop") or []
            if isinstance(user_stops, str):
                user_stops = [user_stops]
            stop_strs = [str(s) for s in user_stops if s] + ["<|im_end|>", "<|startoftext|>"]

            req_id = f"{'chatcmpl' if is_chat else 'cmpl'}-{int(time.time() * 1000)}"
            created = int(time.time())
            daemon_req = {
                "cmd": "generate",
                "prompt_ids": prompt_ids,
                "max_tokens": max_tokens,
                "temperature": temperature,
                "top_p": top_p,
                "top_k": top_k,
                "repetition_penalty": rep_pen,
                "stop_ids": [tok.im_end_id, tok.bos_id],
                "reuse_prefix": reuse_prefix,
            }

            if stream:
                self.send_response(200)
                self._cors_headers()
                self.send_header("Content-Type", "text/event-stream; charset=utf-8")
                self.send_header("Cache-Control", "no-cache")
                self.send_header("Connection", "close")
                self.end_headers()
                self.close_connection = True

                gen_ids: list[int] = []
                emitted_text = ""
                prefill_info: dict = {}
                finish_reason = "stop"
                stop_triggered = False

                try:
                    for ev in bridge.generate_stream(daemon_req):
                        etype = ev.get("event")
                        if etype == "prefill":
                            prefill_info = ev
                        elif etype == "token":
                            gen_ids.append(int(ev["token_id"]))
                            full_txt = tok.decode(gen_ids, skip_special_tokens=True)
                            # Hold incomplete trailing UTF-8 replacement char until next byte completes.
                            if full_txt.endswith("\ufffd"):
                                continue
                            # Check string-level stop sequences.
                            hit_stop = None
                            for st_s in stop_strs:
                                idx = full_txt.find(st_s)
                                if idx != -1:
                                    full_txt = full_txt[:idx]
                                    hit_stop = st_s
                                    break
                            delta = full_txt[len(emitted_text):]
                            if delta:
                                emitted_text = full_txt
                                chunk = {
                                    "id": req_id,
                                    "object": "chat.completion.chunk" if is_chat else "text_completion",
                                    "created": created,
                                    "model": model_id,
                                    "choices": [{
                                        "index": 0,
                                        "delta": {"content": delta} if is_chat else {},
                                        "text": delta if not is_chat else None,
                                        "finish_reason": None,
                                    }],
                                    "timings": {
                                        "decode_tok_s": ev.get("tok_s", 0.0),
                                        "step_ms": ev.get("step_ms", 0.0),
                                        "prefill_tok_s": prefill_info.get("prefill_tok_s", 0.0),
                                        "prompt_tokens": prefill_info.get("prompt_tokens", len(prompt_ids)),
                                        "cached_tokens": prefill_info.get("cached_tokens", 0),
                                        "ctx_len": int(ev.get("pos", 0)) + 1,
                                    },
                                }
                                if is_chat:
                                    chunk["choices"][0].pop("text", None)
                                else:
                                    chunk["choices"][0].pop("delta", None)
                                self.wfile.write(f"data: {json.dumps(chunk, ensure_ascii=False)}\n\n".encode("utf-8"))
                                self.wfile.flush()
                            if hit_stop is not None:
                                stop_triggered = True
                                finish_reason = "stop"
                                bridge.abort()
                        elif etype == "done":
                            if not stop_triggered:
                                finish_reason = ev.get("finish_reason", "stop")
                            # Flush any final buffered text.
                            final_txt = tok.decode(gen_ids, skip_special_tokens=True)
                            for st_s in stop_strs:
                                idx = final_txt.find(st_s)
                                if idx != -1:
                                    final_txt = final_txt[:idx]
                            rem = final_txt[len(emitted_text):]
                            if rem:
                                emitted_text = final_txt
                                chunk = {
                                    "id": req_id,
                                    "object": "chat.completion.chunk" if is_chat else "text_completion",
                                    "created": created,
                                    "model": model_id,
                                    "choices": [{
                                        "index": 0,
                                        "delta": {"content": rem} if is_chat else {},
                                        "text": rem if not is_chat else None,
                                        "finish_reason": None,
                                    }],
                                }
                                if is_chat:
                                    chunk["choices"][0].pop("text", None)
                                else:
                                    chunk["choices"][0].pop("delta", None)
                                self.wfile.write(f"data: {json.dumps(chunk, ensure_ascii=False)}\n\n".encode("utf-8"))
                            final_chunk = {
                                "id": req_id,
                                "object": "chat.completion.chunk" if is_chat else "text_completion",
                                "created": created,
                                "model": model_id,
                                "choices": [{
                                    "index": 0,
                                    "delta": {} if is_chat else None,
                                    "text": "" if not is_chat else None,
                                    "finish_reason": finish_reason,
                                }],
                                "usage": {
                                    "prompt_tokens": ev.get("prompt_tokens", len(prompt_ids)),
                                    "completion_tokens": ev.get("completion_tokens", len(gen_ids)),
                                    "total_tokens": ev.get("prompt_tokens", len(prompt_ids)) + ev.get("completion_tokens", len(gen_ids)),
                                },
                                "timings": {
                                    "done": True,
                                    "ttft_ms": ev.get("ttft_ms", 0.0),
                                    "prefill_ms": ev.get("prefill_ms", 0.0),
                                    "prefill_tok_s": ev.get("prefill_tok_s", 0.0),
                                    "decode_ms": ev.get("decode_ms", 0.0),
                                    "decode_tok_s": ev.get("decode_tok_s", 0.0),
                                    "prompt_tokens": ev.get("prompt_tokens", len(prompt_ids)),
                                    "cached_tokens": ev.get("cached_tokens", 0),
                                    "completion_tokens": ev.get("completion_tokens", len(gen_ids)),
                                    "ctx_len": ev.get("ctx_len", 0),
                                },
                            }
                            if is_chat:
                                final_chunk["choices"][0].pop("text", None)
                            else:
                                final_chunk["choices"][0].pop("delta", None)
                            self.wfile.write(f"data: {json.dumps(final_chunk, ensure_ascii=False)}\n\n".encode("utf-8"))
                            self.wfile.write(b"data: [DONE]\n\n")
                            self.wfile.flush()
                        elif etype == "error":
                            err_chunk = {"error": {"message": ev.get("message", "hardware error")}}
                            self.wfile.write(f"data: {json.dumps(err_chunk, ensure_ascii=False)}\n\n".encode("utf-8"))
                            self.wfile.write(b"data: [DONE]\n\n")
                            self.wfile.flush()
                except (BrokenPipeError, ConnectionResetError):
                    bridge.abort()
                return

            # Non-streaming OpenAI JSON response
            gen_ids = []
            done_ev: dict = {}
            for ev in bridge.generate_stream(daemon_req):
                etype = ev.get("event")
                if etype == "token":
                    gen_ids.append(int(ev["token_id"]))
                    cur_txt = tok.decode(gen_ids, skip_special_tokens=True)
                    if any(st_s in cur_txt for st_s in stop_strs):
                        bridge.abort()
                elif etype == "done":
                    done_ev = ev
                elif etype == "error":
                    self._send_json(500, {"error": {"message": ev.get("message", "hardware error")}})
                    return

            full_text = tok.decode(gen_ids, skip_special_tokens=True)
            for st_s in stop_strs:
                idx = full_text.find(st_s)
                if idx != -1:
                    full_text = full_text[:idx]

            p_toks = int(done_ev.get("prompt_tokens", len(prompt_ids)))
            c_toks = int(done_ev.get("completion_tokens", len(gen_ids)))
            if is_chat:
                choice = {
                    "index": 0,
                    "message": {"role": "assistant", "content": full_text},
                    "finish_reason": done_ev.get("finish_reason", "stop"),
                }
            else:
                choice = {
                    "index": 0,
                    "text": full_text,
                    "finish_reason": done_ev.get("finish_reason", "stop"),
                }

            self._send_json(200, {
                "id": req_id,
                "object": "chat.completion" if is_chat else "text_completion",
                "created": created,
                "model": model_id,
                "choices": [choice],
                "usage": {
                    "prompt_tokens": p_toks,
                    "completion_tokens": c_toks,
                    "total_tokens": p_toks + c_toks,
                },
                "timings": {
                    "ttft_ms": done_ev.get("ttft_ms", 0.0),
                    "prefill_ms": done_ev.get("prefill_ms", 0.0),
                    "prefill_tok_s": done_ev.get("prefill_tok_s", 0.0),
                    "decode_ms": done_ev.get("decode_ms", 0.0),
                    "decode_tok_s": done_ev.get("decode_tok_s", 0.0),
                    "cached_tokens": done_ev.get("cached_tokens", 0),
                    "ctx_len": done_ev.get("ctx_len", 0),
                },
            })

    return Handler


def main() -> None:
    ap = argparse.ArgumentParser(description="ZU11EG airtllm_v3 LFM2.5-8B-A1B OpenAI API + WebUI Server")
    ap.add_argument("--daemon-bin", required=True, help="Path to airtllm_lfm25_daemon binary")
    ap.add_argument("--pack-dir", required=True, help="Path to LFM2.5 pack metadata dir")
    ap.add_argument("--tokenizer", required=True, help="Path to LFM2.5 tokenizer.json")
    ap.add_argument("--host", default="0.0.0.0")
    ap.add_argument("--port", type=int, default=18080)
    ap.add_argument("--ddr-base", default="0x0800000000")
    ap.add_argument("--ddr-size", default="0x80000000")
    ap.add_argument("--clk-hp", default="225.0")
    ap.add_argument("--preloaded-ch2", action="store_true")
    ap.add_argument("--preloaded-emb", action="store_true")
    ap.add_argument("--skip-boot", action="store_true")
    ap.add_argument("--fix-afifs", action="store_true")
    ap.add_argument("--mock", action="store_true")
    args = ap.parse_args()

    tok = LfmTokenizer(args.tokenizer)
    cmd = [
        args.daemon_bin,
        "--pack-dir", args.pack_dir,
        "--ddr-base", args.ddr_base,
        "--ddr-size", args.ddr_size,
        "--clk-hp", str(args.clk_hp),
    ]
    if args.preloaded_ch2:
        cmd.append("--preloaded-ch2")
    if args.preloaded_emb:
        cmd.append("--preloaded-emb")
    if args.skip_boot:
        cmd.append("--skip-boot")
    if args.fix_afifs:
        cmd.append("--fix-afifs")
    if args.mock:
        cmd.append("--mock")

    bridge = DaemonBridge(cmd)
    print(f"[AIRTLLM-SERVER] Listening on http://{args.host}:{args.port} | ready={bridge.ready_info}", flush=True)

    class ThreadedHTTPServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
        allow_reuse_address = True
        daemon_threads = True

    httpd = ThreadedHTTPServer((args.host, args.port), make_handler(bridge, tok))
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()
        bridge.close()


if __name__ == "__main__":
    main()
