#!/usr/bin/env python3
"""
Zero-dependency client for Tencent Hunyuan3D-2 / 2.1 api_server.py running on
kyle-dt over Tailscale (default: http://100.114.148.58:8081/generate).

Sends a studio reference image and writes the returned sculpted PBR .glb file.

Usage:
    python3 tools/art_gen/strata_3d_client.py \
        docs/concept/3d_refs/delver_apose.jpg \
        docs/models_raw/delver_raw.glb

    # Or batch-convert all 3 starter Pale Strata assets:
    python3 tools/art_gen/strata_3d_client.py --batch-m1
"""

import argparse
import base64
import json
import os
import sys
import urllib.error
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DEFAULT_ENDPOINT = "http://100.114.148.58:8081/generate"


def generate_mesh(image_path: str, out_glb: str, endpoint: str, texture: bool = True, seed: int = 42) -> None:
    if not os.path.isfile(image_path):
        raise FileNotFoundError(f"Missing input image: {image_path}")

    with open(image_path, "rb") as f:
        img_b64 = base64.b64encode(f.read()).decode("ascii")

    payload = {
        "image": img_b64,
        "texture": texture,
        "type": "glb",
        "seed": seed,
        "octree_resolution": 256,
        "num_inference_steps": 30,
        "guidance_scale": 5.0,
        "face_count": 30000,
    }
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(
        endpoint,
        data=data,
        headers={"Content-Type": "application/json"},
        method="POST",
    )

    print(f"==> Sending {os.path.basename(image_path)} -> {endpoint} (texture={texture})...")
    try:
        with urllib.request.urlopen(req, timeout=600) as resp:
            raw = resp.read()
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"HTTP {e.code} from {endpoint}: {body[:500]}") from e

    # Handle either raw GLB bytes or JSON containing base64/path
    os.makedirs(os.path.dirname(os.path.abspath(out_glb)), exist_ok=True)
    if raw[:4] == b"glTF":
        with open(out_glb, "wb") as f:
            f.write(raw)
    else:
        parsed = json.loads(raw.decode("utf-8"))
        b64_glb = parsed.get("glb") or parsed.get("mesh") or parsed.get("model")
        if not b64_glb:
            raise RuntimeError(f"Unexpected JSON response keys: {list(parsed.keys())}")
        with open(out_glb, "wb") as f:
            f.write(base64.b64decode(b64_glb))

    size_mb = os.path.getsize(out_glb) / (1024.0 * 1024.0)
    print(f"    Saved sculpted PBR GLB -> {out_glb} ({size_mb:.2f} MB)")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("input_image", nargs="?", help="Input studio reference image")
    p.add_argument("output_glb", nargs="?", help="Destination .glb path")
    p.add_argument("--endpoint", default=DEFAULT_ENDPOINT)
    p.add_argument("--no-texture", action="store_true")
    p.add_argument("--seed", type=int, default=42)
    p.add_argument("--batch-m1", action="store_true", help="Convert Delver, Calcified Husk, and Pick-Hammer")
    args = p.parse_args()

    if args.batch_m1:
        jobs = [
            ("docs/concept/3d_refs/delver_apose.jpg", "docs/models_raw/delver_raw.glb"),
            ("docs/concept/3d_refs/calcified_husk_apose.jpg", "docs/models_raw/calcified_husk_raw.glb"),
            ("docs/concept/3d_refs/monolith_pickhammer.jpg", "docs/models_raw/pickhammer_raw.glb"),
        ]
        for rel_in, rel_out in jobs:
            generate_mesh(
                os.path.join(ROOT, rel_in),
                os.path.join(ROOT, rel_out),
                args.endpoint,
                texture=not args.no_texture,
                seed=args.seed,
            )
        print("All M1 sculpted raw GLBs downloaded!")
        return

    if not args.input_image or not args.output_glb:
        p.error("Provide <input_image> <output_glb> or pass --batch-m1")

    generate_mesh(args.input_image, args.output_glb, args.endpoint, texture=not args.no_texture, seed=args.seed)


if __name__ == "__main__":
    main()
