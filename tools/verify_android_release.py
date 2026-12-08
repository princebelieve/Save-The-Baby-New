"""Verify release content, native alignment, and APK/AAB content parity."""
import argparse
import hashlib
import json
import re
import struct
import subprocess
import zipfile
from pathlib import Path


def read_sparse_pck(data: bytes):
    magic, version = struct.unpack_from("<II", data, 0)
    assert magic == 0x43504447, "Invalid Godot PCK magic"
    assert version == 3, f"Unsupported Godot sparse PCK version: {version}"
    engine = struct.unpack_from("<III", data, 8)
    pack_flags = struct.unpack_from("<I", data, 20)[0]
    directory_offset = struct.unpack_from("<Q", data, 32)[0]
    assert directory_offset + 4 <= len(data), "Invalid Godot PCK directory offset"
    count = struct.unpack_from("<I", data, directory_offset)[0]
    position = directory_offset + 4
    entries = {}
    for _ in range(count):
        path_length = struct.unpack_from("<I", data, position)[0]
        position += 4
        path = data[position:position + path_length].decode("utf-8").rstrip("\0")
        position += path_length
        _, size = struct.unpack_from("<QQ", data, position)
        position += 16
        digest = data[position:position + 16]
        position += 16
        flags = struct.unpack_from("<I", data, position)[0]
        position += 4
        assert path and path not in entries, f"Invalid or duplicate Godot PCK path: {path}"
        entries[path] = (size, digest, flags)
    assert position <= len(data), "Godot PCK directory exceeds the pack"
    return engine, pack_flags, entries


def check(bundle: Path, apk: Path, root: Path, aapt2: Path | None = None):
    report = {"artifacts": {}, "native_alignment": [], "json_files_verified": 0}
    with zipfile.ZipFile(bundle) as aab, zipfile.ZipFile(apk) as application:
        bundle_assets = {name.split("/assets/", 1)[1]: name for name in aab.namelist() if "/assets/" in name and not name.endswith("/")}
        for path, archive, prefix in [(bundle, aab, "base/"), (apk, application, "")]:
            names = archive.namelist()
            assert not any("/assets/tests/" in "/" + name or name.endswith(".jks") or "/assets/server/" in "/" + name for name in names), "Private/development content in release"
            report["artifacts"][path.name] = {"bytes": path.stat().st_size, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
            for name in names:
                if name.startswith(prefix + "lib/arm64-v8a/") and name.endswith(".so"):
                    data = archive.read(name)
                    assert data[:5] == b"\x7fELF\x02"
                    offset = struct.unpack_from("<Q", data, 32)[0]
                    size, count = struct.unpack_from("<HH", data, 54)
                    alignments = []
                    for index in range(count):
                        header = struct.unpack_from("<IIQQQQQQ", data, offset + index * size)
                        if header[0] == 1:
                            assert header[7] >= 16384, f"16KB segment alignment missing: {name}"
                            alignments.append(header[7])
                    report["native_alignment"].append({"artifact": path.name, "library": name, "load_alignments": alignments})
        for name in aab.namelist():
            if name.startswith("base/lib/") and name.endswith(".so"):
                assert aab.read(name) == application.read(name.removeprefix("base/")), f"APK/AAB native library mismatch: {name}"
        for folder in ["levels", "stories", "configs"]:
            for source in (root / folder).rglob("*.json"):
                relative = source.relative_to(root).as_posix()
                name = "assets/" + relative
                assert aab.read(bundle_assets[relative]) == source.read_bytes(), f"AAB content mismatch: {relative}"
                assert application.read(name) == source.read_bytes(), f"APK content mismatch: {relative}"
                report["json_files_verified"] += 1
        aab_assets = {"assets/" + name: entry for name, entry in bundle_assets.items()}
        apk_assets = {name for name in application.namelist() if name.startswith("assets/")}
        # AGP packages APK runtime profiles separately from bundle metadata.
        apk_assets -= {"assets/dexopt/baseline.prof", "assets/dexopt/baseline.profm"}
        apk_only_assets = apk_assets - set(aab_assets)
        assert not apk_only_assets, "APK contains assets missing from the AAB"
        matching_assets = apk_assets & set(aab_assets)
        for name in matching_assets:
            bundle_name = aab_assets[name]
            # The sparse pack directory changes with format-specific resources.
            # Its logical entries and external payloads are compared below.
            if name == "assets/assets.sparsepck":
                continue
            assert aab.getinfo(bundle_name).CRC == application.getinfo(name).CRC, f"APK/AAB asset mismatch: {name}"
        pck_asset = "assets/assets.sparsepck"
        assert pck_asset in aab_assets and pck_asset in apk_assets, "Sparse PCK missing from an Android artifact"
        aab_pck = read_sparse_pck(aab.read(aab_assets[pck_asset]))
        apk_pck = read_sparse_pck(application.read(pck_asset))
        assert aab_pck[:2] == apk_pck[:2], "APK/AAB Godot sparse PCK headers differ"
        aab_entries, apk_entries = aab_pck[2], apk_pck[2]
        assert not (set(apk_entries) - set(aab_entries)), "APK PCK entries are missing from the AAB"
        for path, entry in apk_entries.items():
            assert aab_entries[path] == entry, f"APK/AAB Godot PCK entry mismatch: {path}"
        for path, (size, digest, _) in aab_entries.items():
            assert path in bundle_assets, f"AAB PCK payload is missing: {path}"
            bundle_payload = aab.read(bundle_assets[path])
            assert len(bundle_payload) == size and hashlib.md5(bundle_payload).digest() == digest, f"AAB PCK payload failed integrity check: {path}"
            if path in apk_entries:
                apk_path = "assets/" + path
                assert apk_path in apk_assets, f"APK PCK payload is missing: {path}"
                apk_payload = application.read(apk_path)
                assert apk_payload == bundle_payload, f"APK/AAB PCK payload differs: {path}"
        report["matching_asset_count"] = len(matching_assets) - 1
        report["bundle_only_asset_count"] = len(set(aab_assets) - apk_assets)
        report["matching_sparse_pck_entries"] = len(apk_entries)
        report["bundle_only_sparse_pck_entries"] = len(set(aab_entries) - set(apk_entries))
        report["bundle_sparse_pck_payloads_verified"] = len(aab_entries)
    if aapt2:
        badging = subprocess.run([str(aapt2), "dump", "badging", str(apk)], check=True, capture_output=True, text=True).stdout
        version = int(re.search(r"version/code=(\d+)", (root / "export_presets.cfg").read_text()).group(1))
        assert f"name='com.savethebaby.game' versionCode='{version}'" in badging
        assert "targetSdkVersion:'36'" in badging and "minSdkVersion:'24'" in badging
        assert not re.search(r"^\s*uses-feature: name='android.hardware.vulkan", badging, re.M), "Required Vulkan would exclude older phones"
        report["manifest"] = {"package": "com.savethebaby.game", "version_code": version, "target_sdk": 36, "min_sdk": 24, "vulkan_required": False}
    output = bundle.with_name(bundle.stem + "-content-verification.json")
    output.write_text(json.dumps(report, indent=2) + "\n")
    print(f"Verified {report['json_files_verified']} source JSON files, {report['matching_asset_count']} matching assets, ARM64 ELF alignment; report: {output}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path)
    parser.add_argument("apk", type=Path)
    parser.add_argument("--aapt2", type=Path)
    args = parser.parse_args()
    check(args.bundle, args.apk, Path(__file__).resolve().parent.parent, args.aapt2)
