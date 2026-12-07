#!/usr/bin/env python3
"""Generate icy-tower art assets via SwarmUI HTTP API (local, default http://localhost:7801).

Env: SWARM_URL, MODEL_MATCH (default qwen_image_2.1), SEED (default 42; -1 = random per asset),
STEPS (default 30), NEG_PROMPT, CFG, SAMPLER, SCHEDULER (unset = Swarm defaults).
Usage: swarm_gen.py [prompts_file] [out_dir]
"""
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

BASE = os.environ.get("SWARM_URL", "http://localhost:7801").rstrip("/")
MODEL_MATCH = os.environ.get("MODEL_MATCH", "qwen_image_2.1").lower()
SEED = int(os.environ.get("SEED", "42"))
STEPS = int(os.environ.get("STEPS", "30"))
NEG = os.environ.get("NEG_PROMPT", "text, letters, watermark, logo, blurry, lowres, jpeg artifacts, dark, dim, underexposed, muddy, low contrast, extra arms, extra limbs, duplicate limbs, deformed hands, mutated anatomy")
EXTRA = {}
if os.environ.get("CFG"):
    EXTRA["cfgscale"] = float(os.environ["CFG"])
if os.environ.get("SAMPLER"):
    EXTRA["sampler"] = os.environ["SAMPLER"]
if os.environ.get("SCHEDULER"):
    EXTRA["scheduler"] = os.environ["SCHEDULER"]
PROMPTS_FILE = sys.argv[1] if len(sys.argv) > 1 else "art/prompts.tsv"
OUT_DIR = sys.argv[2] if len(sys.argv) > 2 else "art/raw"


def api(route, payload, timeout=3600):
    req = urllib.request.Request(
        f"{BASE}/API/{route}",
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return json.loads(resp.read().decode("utf-8"))


def new_session():
    return api("GetNewSession", {}, timeout=30)["session_id"]


def resolve_model(session_id):
    data = api(
        "ListModels",
        {"session_id": session_id, "path": "", "depth": 3, "subtype": "Stable-Diffusion"},
        timeout=60,
    )
    names = [m.get("name", "") for m in data.get("files", [])]
    match = next((n for n in names if MODEL_MATCH in n.lower()), None)
    if not match:
        qwen = [n for n in names if "qwen" in n.lower()]
        print(f"no model matching '{MODEL_MATCH}'. qwen-ish models available: {qwen or names[:15]}", file=sys.stderr)
        sys.exit(1)
    return match


def generate(session_id, model, prompt, width, height, seed):
    payload = {
        "session_id": session_id,
        "images": 1,
        "prompt": prompt,
        "negative_prompt": NEG,
        "model": model,
        "width": width,
        "height": height,
        "steps": STEPS,
        "seed": seed,
        **EXTRA,
    }
    data = api("GenerateText2Image", payload)
    if data.get("error"):
        print(f"swarm error: {data['error']}", file=sys.stderr)
        sys.exit(1)
    images = data.get("images", [])
    if not images:
        print(f"no images returned: {json.dumps(data)[:400]}", file=sys.stderr)
        sys.exit(1)
    return images[0] if isinstance(images[0], str) else images[0]["image"]


def download(url_path, dest):
    url = f"{BASE}/{url_path.lstrip('/')}"
    url = url.split("://", 1)[0] + "://" + urllib.parse.urlsplit(url).netloc + urllib.parse.quote(urllib.parse.urlsplit(url).path)
    with urllib.request.urlopen(url, timeout=60) as resp:
        with open(dest, "wb") as f:
            f.write(resp.read())


def main():
    try:
        session_id = new_session()
    except (urllib.error.URLError, ConnectionError) as exc:
        print(f"cannot reach SwarmUI at {BASE} ({exc}). Start it with ./launch-linux.sh, or set SWARM_URL if the port changed.", file=sys.stderr)
        sys.exit(1)
    model = resolve_model(session_id)
    print(f"model: {model}")
    os.makedirs(OUT_DIR, exist_ok=True)
    n = 0
    with open(PROMPTS_FILE, encoding="utf-8-sig") as fh:
        for line in fh:
            line = line.rstrip("\n")
            if not line or line.startswith("#") or line.startswith("id|"):
                continue
            parts = line.split("|", 2)
            if len(parts) != 3:
                continue
            asset_id, size, prompt = parts
            out = os.path.join(OUT_DIR, f"{asset_id}.png")
            if os.path.isfile(out):
                print(f"[skip] {asset_id}")
                continue
            width, height = (int(v) for v in size.lower().split("x"))
            seed = -1 if SEED < 0 else SEED + n
            print(f"[gen ] {asset_id} {size} seed={seed}")
            try:
                image_path = generate(session_id, model, prompt, width, height, seed)
            except urllib.error.HTTPError as exc:
                if exc.code == 403 or "invalid_session" in str(exc).lower():
                    session_id = new_session()
                    image_path = generate(session_id, model, prompt, width, height, seed)
                else:
                    raise
            download(image_path, out)
            print(f"[ ok ] {out}")
            n += 1
    print(f"done: {n} generated")


if __name__ == "__main__":
    main()
