#!/usr/bin/env python3
"""
Zero-dependency ComfyUI API client for Hunyuan3D-2.1 running on kyle-dt
(http://100.114.148.58:8188).

Uploads a studio reference image, queues the native ComfyUI Hunyuan3D-2.1
shape workflow (ImageOnlyCheckpointLoader -> CLIPVisionEncode ->
Hunyuan3Dv2Conditioning -> KSampler -> VAEDecodeHunyuan3D -> VoxelToMesh ->
MeshSmoothNormals -> SaveGLB), waits for completion, and downloads the .glb.

Usage:
    python3 tools/art_gen/comfy_3d_client.py --batch-m1
    python3 tools/art_gen/comfy_3d_client.py <image_path> <output_glb>
"""

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DEFAULT_COMFY = "http://100.114.148.58:8188"


def upload_image(base_url: str, local_path: str) -> str:
    boundary = "----PaleStrataBoundary" + uuid.uuid4().hex
    fname = os.path.basename(local_path)
    with open(local_path, "rb") as f:
        img_bytes = f.read()

    ext = os.path.splitext(fname)[1].lower()
    mime = "image/png" if ext == ".png" else "image/jpeg"

    body = (
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="image"; filename="{fname}"\r\n'
        f"Content-Type: {mime}\r\n\r\n"
    ).encode("utf-8") + img_bytes + (
        f"\r\n--{boundary}\r\n"
        f'Content-Disposition: form-data; name="overwrite"\r\n\r\ntrue\r\n'
        f"--{boundary}--\r\n"
    ).encode("utf-8")

    req = urllib.request.Request(
        f"{base_url}/upload/image",
        data=body,
        headers={"Content-Type": f"multipart/form-data; boundary={boundary}"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        res = json.loads(resp.read().decode("utf-8"))
    return str(res["name"])


def build_hunyuan21_workflow(
    uploaded_image_name: str,
    prefix: str,
    seed: int = 42,
    steps: int = 20,
    cfg: float = 5.5,
    octree_res: int = 192,
) -> dict:
    return {
        "1": {
            "class_type": "ImageOnlyCheckpointLoader",
            "inputs": {"ckpt_name": "hunyuan_3d_v2.1.safetensors"},
        },
        "2": {
            "class_type": "LoadImage",
            "inputs": {"image": uploaded_image_name},
        },
        "3": {
            "class_type": "CLIPVisionEncode",
            "inputs": {
                "clip_vision": ["1", 1],
                "image": ["2", 0],
                "crop": "none",
            },
        },
        "4": {
            "class_type": "Hunyuan3Dv2Conditioning",
            "inputs": {"clip_vision_output": ["3", 0]},
        },
        "5": {
            "class_type": "EmptyLatentHunyuan3Dv2",
            "inputs": {"resolution": 3072, "batch_size": 1},
        },
        "6": {
            "class_type": "ModelSamplingAuraFlow",
            "inputs": {"model": ["1", 0], "shift": 1.0},
        },
        "7": {
            "class_type": "KSampler",
            "inputs": {
                "model": ["6", 0],
                "seed": seed,
                "steps": steps,
                "cfg": cfg,
                "sampler_name": "euler",
                "scheduler": "normal",
                "positive": ["4", 0],
                "negative": ["4", 1],
                "latent_image": ["5", 0],
                "denoise": 1.0,
            },
        },
        "8": {
            "class_type": "VAEDecodeHunyuan3D",
            "inputs": {
                "samples": ["7", 0],
                "vae": ["1", 2],
                "num_chunks": 4000,
                "octree_resolution": octree_res,
            },
        },
        "9": {
            "class_type": "VoxelToMeshBasic",
            "inputs": {
                "voxel": ["8", 0],
                "threshold": 0.6,
            },
        },
        "10": {
            "class_type": "MeshSmoothNormals",
            "inputs": {
                "mesh": ["9", 0],
                "crease_angle": 60.0,
            },
        },
        "11": {
            "class_type": "SaveGLB",
            "inputs": {
                "mesh": ["10", 0],
                "filename_prefix": f"pale_strata/{prefix}",
            },
        },
    }


def queue_and_download(base_url: str, image_path: str, out_glb: str, seed: int = 42, steps: int = 28) -> None:
    stem = os.path.splitext(os.path.basename(out_glb))[0]
    print(f"==> Uploading {os.path.basename(image_path)} to {base_url}...")
    uploaded = upload_image(base_url, image_path)

    wf = build_hunyuan21_workflow(uploaded, prefix=stem, seed=seed, steps=steps)
    payload = json.dumps({"prompt": wf, "client_id": "pale-strata-cli"}).encode("utf-8")
    req = urllib.request.Request(
        f"{base_url}/prompt",
        data=payload,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            res = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        raise RuntimeError(f"ComfyUI rejected workflow: {e.code} {e.read().decode('utf-8', 'replace')}") from e

    prompt_id = res["prompt_id"]
    print(f"    Queued prompt_id={prompt_id} on RTX 3080 Ti; waiting for Hunyuan3D-2.1...")

    t0 = time.time()
    history_entry = None
    while time.time() - t0 < 900:
        time.sleep(3.0)
        try:
            with urllib.request.urlopen(f"{base_url}/history/{prompt_id}", timeout=30) as resp:
                hist = json.loads(resp.read().decode("utf-8"))
        except (TimeoutError, urllib.error.URLError, OSError):
            continue
        if prompt_id in hist:
            history_entry = hist[prompt_id]
            break

    if history_entry is None:
        raise TimeoutError(f"Timed out waiting for prompt_id={prompt_id}")

    status = history_entry.get("status", {})
    if status.get("status_str") == "error":
        raise RuntimeError(f"ComfyUI execution error: {json.dumps(status)[:800]}")

    # Locate saved GLB artifact in node 11 outputs
    outputs = history_entry.get("outputs", {})
    file_info = None
    for node_out in outputs.values():
        for key in ("3d", "meshes", "mesh", "files", "result", "images"):
            items = node_out.get(key)
            if isinstance(items, list) and items and isinstance(items[0], dict) and "filename" in items[0]:
                file_info = items[0]
                break
        if file_info:
            break

    if not file_info:
        raise RuntimeError(f"Could not find output GLB in ComfyUI history outputs: {json.dumps(outputs)[:800]}")

    q = urllib.parse.urlencode({
        "filename": file_info["filename"],
        "subfolder": file_info.get("subfolder", ""),
        "type": file_info.get("type", "output"),
    })
    dl_url = f"{base_url}/view?{q}"
    os.makedirs(os.path.dirname(os.path.abspath(out_glb)), exist_ok=True)
    with urllib.request.urlopen(dl_url, timeout=60) as resp:
        glb_bytes = resp.read()
    with open(out_glb, "wb") as f:
        f.write(glb_bytes)

    elapsed = time.time() - t0
    print(f"    Downloaded {file_info['filename']} -> {out_glb} ({len(glb_bytes)/(1024*1024):.2f} MB in {elapsed:.1f}s)")


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("input_image", nargs="?")
    p.add_argument("output_glb", nargs="?")
    p.add_argument("--url", default=DEFAULT_COMFY)
    p.add_argument("--seed", type=int, default=42)
    p.add_argument("--steps", type=int, default=28)
    p.add_argument("--batch-m1", action="store_true")
    args = p.parse_args()

    if args.batch_m1:
        jobs = [
            ("docs/concept/3d_refs/delver_apose.jpg", "docs/models_raw/delver_raw.glb"),
            ("docs/concept/3d_refs/calcified_husk_apose.jpg", "docs/models_raw/calcified_husk_raw.glb"),
            ("docs/concept/3d_refs/monolith_pickhammer.jpg", "docs/models_raw/pickhammer_raw.glb"),
        ]
        for rel_in, rel_out in jobs:
            queue_and_download(args.url, os.path.join(ROOT, rel_in), os.path.join(ROOT, rel_out), seed=args.seed, steps=args.steps)
        print("All 3 Hunyuan3D-2.1 sculpted GLBs generated and downloaded!")
        return

    if not args.input_image or not args.output_glb:
        p.error("Provide <input_image> <output_glb> or --batch-m1")
    queue_and_download(args.url, args.input_image, args.output_glb, seed=args.seed, steps=args.steps)


if __name__ == "__main__":
    main()
