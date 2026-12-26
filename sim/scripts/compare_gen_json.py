#!/usr/bin/env python3
"""Compare Verilator RTL autoregressive generation JSON vs Golden 0-ULP trace JSON
and decode real English text using local HuggingFace tokenizer.json (no PyTorch needed)."""
import argparse
import json
import sys
from pathlib import Path
from tokenizers import Tokenizer


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rtl-json", required=True)
    ap.add_argument("--golden-json", required=True)
    ap.add_argument("--tokenizer", required=True)
    ap.add_argument("--label", default="MODEL")
    args = ap.parse_args()

    rtl = json.loads(Path(args.rtl_json).read_text())
    gld = json.loads(Path(args.golden_json).read_text())
    tok = Tokenizer.from_file(args.tokenizer)

    rtl_steps = rtl["steps"]
    gld_steps = gld["gen_steps"]
    n = min(len(rtl_steps), len(gld_steps))

    id_mm = 0
    ulp_mm = 0
    for i in range(n):
        rtk = rtl_steps[i]["global_topk"]
        gtk = gld_steps[i]["global_topk"]
        step_id_mm = 0
        step_sc_mm = 0
        for r in range(min(len(rtk), len(gtk))):
            if int(rtk[r][0]) != int(gtk[r][0]):
                step_id_mm += 1
            if int(rtk[r][1]) != int(gtk[r][1]):
                step_sc_mm += 1
        id_mm += step_id_mm
        ulp_mm += step_sc_mm
        if step_id_mm or step_sc_mm:
            print(f"  [MISMATCH][{args.label}] step={i}: id_mm={step_id_mm} sc_mm={step_sc_mm} "
                  f"rtl_top1={rtk[0]} gld_top1={gtk[0]}")

    rtl_ids = [int(x) for x in rtl["gen_ids"][:n]]
    gld_ids = [int(x) for x in gld["golden_gen_ids"][:n]]
    hf_ids = [int(x) for x in gld.get("hf_fp32_ids", gld.get("hf_fp32_gen_ids", []))[:n]]

    rtl_text = tok.decode(rtl_ids)
    gld_text = tok.decode(gld_ids)
    hf_text = tok.decode(hf_ids) if hf_ids else ""
    hf_match = sum(1 for a, b in zip(rtl_ids, hf_ids) if a == b)

    ok = (n == len(gld_steps)) and (rtl_ids == gld_ids) and (id_mm == 0) and (ulp_mm == 0)
    status = "PASS" if ok else "FAIL"
    print(f"[{status}][{args.label}] steps={n}/{len(gld_steps)} id_mm={id_mm}/{n*16} ulp_mm={ulp_mm}/{n*16} "
          f"vs_HF_FP32={hf_match}/{len(hf_ids)}")
    print(f"  Prompt     : {gld.get('prompt', '')!r}")
    print(f"  RTL  ({n:2d}t) : {rtl_text!r}")
    print(f"  Gold ({n:2d}t) : {gld_text!r}")
    if hf_ids:
        print(f"  HF32 ({len(hf_ids):2d}t) : {hf_text!r}")
    print(f"  RTL  IDs   : {rtl_ids}")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
