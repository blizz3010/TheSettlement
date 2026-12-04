#!/bin/sh
# Byte-identical rebuild check: two fresh builds with the working tools, one with the shipped tools/ copy, and the new textures regenerated into a scratch dir.  usage: rebuild_check.sh <handoff_dir> <scratch_dir> <out.json>
H="$(cd "$1" && pwd)"; S="$2"; OUTJ="$3"; rm -rf "$S"; mkdir -p "$S"; S="$(cd "$S" && pwd)"
mkdir -p "$S/tools_copy"; cp "$H"/tools/*.py "$H"/tools/*.sh "$H"/tools/*.json "$S/tools_copy/"
for k in 1 2; do sh "$H/tools/build_all.sh" "$S/b$k"; done
cp -r "$H/textures" "$S/textures"; sh "$S/tools_copy/build_all.sh" "$S/b3"
mkdir -p "$S/tx"; sh "$S/tools_copy/collect_textures.sh" "$S/tx" "$(dirname "$H")"
python3 - "$H" "$S" "$OUTJ" <<'PY'
import sys, os, glob, hashlib, json
H, S, OUTJ = sys.argv[1:4]
sha = lambda p: hashlib.sha256(open(p, "rb").read()).hexdigest()
key = lambda p: ("textures/" if "/textures/" in p else "") + os.path.basename(p)
ref = {key(p): sha(p) for p in glob.glob(H + "/*.gltf") + glob.glob(H + "/*.bin") + glob.glob(H + "/textures/*")}
res = {}
for k, d in (("fresh_build_1", "b1"), ("fresh_build_2", "b2"), ("build_from_shipped_tools", "b3")):
    cur = {key(p): sha(p) for p in glob.glob(S + "/" + d + "/*.gltf") + glob.glob(S + "/" + d + "/*.bin") + glob.glob(S + "/" + d + "/textures/*")}
    bad = sorted(n for n in ref if cur.get(n) != ref[n]) + sorted(n for n in cur if n not in ref)
    res[k] = {"files": len(cur), "identical_to_handoff": not bad, "mismatches": bad}
tx = {n: sha(S + "/tx/" + n) for n in os.listdir(S + "/tx")}; bad = [n for n in tx if sha(H + "/textures/" + n) != tx[n]] + [n for n in os.listdir(H + "/textures") if n not in tx]
res["textures_collected_from_source_handoffs"] = {"files": len(tx), "identical_to_handoff": not bad, "note": "tools/collect_textures.sh re-copies every texture from city_road_kit / city_atm / city_bank into a scratch dir; compared byte for byte with textures/ (no texture is generated in this folder)"}
res["files_compared_per_build"] = len(ref); json.dump(res, open(OUTJ, "w"), indent=1); print(json.dumps(res)[:900])
PY
