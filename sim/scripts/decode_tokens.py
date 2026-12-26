#!/usr/bin/env python3
"""Decode generated token IDs using a local HuggingFace tokenizer.json (no PyTorch required)."""
import json
import sys
from pathlib import Path


def main() -> None:
    if len(sys.argv) < 3:
        print(f"Usage: {sys.argv[0]} <model_dir> <id0> [id1 ...]", file=sys.stderr)
        sys.exit(2)
    model_dir = Path(sys.argv[1])
    ids = [int(x) for x in sys.argv[2:]]
    try:
        from tokenizers import Tokenizer
        tok = Tokenizer.from_file(str(model_dir / "tokenizer.json"))
        text = tok.decode(ids, skip_special_tokens=False)
    except Exception:
        from transformers import AutoTokenizer
        tok = AutoTokenizer.from_pretrained(str(model_dir), local_files_only=True)
        text = tok.decode(ids, skip_special_tokens=False)
    print(json.dumps({"ids": ids, "text": text}, ensure_ascii=False))


if __name__ == "__main__":
    main()
