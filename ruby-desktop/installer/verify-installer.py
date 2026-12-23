#!/usr/bin/env python3
"""Check that an NSIS output embeds byte-for-byte the recorded staging payload."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile


def sha(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024*1024), b""):
            h.update(block)
    return h.hexdigest()


def verify(installer: Path, sevenzip: str):
    receipt = json.loads(installer.with_suffix(".manifest.json").read_text())
    if receipt["file"] != installer.name or receipt["sha256"] != sha(installer) or receipt["bytes"] != installer.stat().st_size:
        raise AssertionError("installer receipt SHA/bytes mismatch")
    with tempfile.TemporaryDirectory(prefix="orbis-nsis-inspect-") as temp:
        root = Path(temp)
        # 7-Zip recognizes and extracts NSIS archives. It does not execute the
        # installer, process its registry actions or launch the application.
        subprocess.run([sevenzip,"t",str(installer.resolve())],check=True,capture_output=True)
        subprocess.run([sevenzip,"x","-y",f"-o{root}",str(installer.resolve())],check=True,capture_output=True)
        expected={r["path"]:r for r in receipt["payload"]}
        extracted=[p for p in root.rglob("*") if p.is_file()]
        candidates=[]
        for p in extracted:
            rel=p.relative_to(root).as_posix()
            if rel == receipt["product"]+".exe" or rel.endswith("/"+receipt["product"]+".exe"):
                candidates.append(p.parent)
        if len(candidates)!=1:
            raise AssertionError(f"expected one payload root for {receipt['product']}, found {len(candidates)}")
        payload_root=candidates[0]
        actual={p.relative_to(payload_root).as_posix():p for p in payload_root.rglob("*") if p.is_file()}
        # NSIS may represent same-name helper payloads as synthetic extra
        # entries. The selected app directory should nevertheless exactly match
        # all staged inputs; compiler plugins live outside this root.
        if set(actual)!=set(expected):
            raise AssertionError(f"embedded payload differs: missing={set(expected)-set(actual)}, extra={set(actual)-set(expected)}")
        for name,r in expected.items():
            path=actual[name]
            if path.stat().st_size != r["bytes"] or sha(path) != r["sha256"]:
                raise AssertionError(f"embedded payload bytes differ: {name}")
        print(f"PASS {receipt['product']}: NSIS CRC/extraction verified, all {len(expected)} payload files matched SHA-256/length ({installer.stat().st_size} installer bytes)")


if __name__ == "__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--sevenzip",required=True)
    p.add_argument("installers",nargs="+",type=Path)
    args=p.parse_args()
    for installer in args.installers:
        verify(installer,args.sevenzip)
