#!/usr/bin/env python3
"""glb_to_shared_gltf.py <in.glb> <out_dir> <texture_uri_prefix>

Lossless GLB -> .gltf + .bin conversion that makes the embedded atlas JPEGs external, so several models share ONE copy
of the atlas (Artie's GLBs each embed the same ~4 MB / ~3.6 MB atlas). Only the image payload moves: every node, mesh,
accessor, material, extra and extension is kept as is. The removed image bytes are cut from the binary buffer and the
remaining buffer views are re-offset (4-byte aligned).

The image files are written to <out_dir>/<texture_uri_prefix>/<image name>.jpg when absent, and verified byte-identical
when already there (the second model of a pair must carry the same atlas).
"""
import json, struct, sys, os, hashlib

def read_glb(p):
    b = open(p, 'rb').read()
    magic, ver, ln = struct.unpack('<4sII', b[:12])
    assert magic == b'glTF' and ver == 2
    off = 12; js = None; bn = None
    while off < len(b):
        cl, ct = struct.unpack('<I4s', b[off:off + 8]); d = b[off + 8:off + 8 + cl]; off += 8 + cl
        if ct == b'JSON': js = json.loads(d)
        elif ct == b'BIN\0': bn = d
    return js, bn

def main(src, out_dir, tex_prefix):
    js, bn = read_glb(src)
    name = os.path.splitext(os.path.basename(src))[0]
    tex_dir = os.path.normpath(os.path.join(out_dir, tex_prefix))
    os.makedirs(tex_dir, exist_ok=True)
    img_bv = set()
    for im in js.get('images', []):
        bv = js['bufferViews'][im['bufferView']]
        data = bn[bv.get('byteOffset', 0):bv.get('byteOffset', 0) + bv['byteLength']]
        fn = im['name'] + '.jpg'
        path = os.path.join(tex_dir, fn)
        if os.path.exists(path):
            assert hashlib.md5(open(path, 'rb').read()).digest() == hashlib.md5(data).digest(), 'atlas differs: ' + fn
        else:
            open(path, 'wb').write(data)
        img_bv.add(im['bufferView'])
        del im['bufferView']; im['uri'] = tex_prefix.rstrip('/') + '/' + fn
        im.pop('mimeType', None)
    remap = {}; new_bvs = []; out = bytearray()
    for i, bv in enumerate(js['bufferViews']):
        if i in img_bv: continue
        while len(out) % 4: out.append(0)
        o = bv.get('byteOffset', 0)
        nb = dict(bv); nb['byteOffset'] = len(out); nb['buffer'] = 0
        out += bn[o:o + bv['byteLength']]
        remap[i] = len(new_bvs); new_bvs.append(nb)
    for a in js.get('accessors', []):
        if 'bufferView' in a: a['bufferView'] = remap[a['bufferView']]
        if 'sparse' in a: raise SystemExit('sparse accessor not handled')
    for m in js.get('meshes', []):
        for p in m['primitives']:
            for t in p.get('targets', []): pass
    js['bufferViews'] = new_bvs
    while len(out) % 4: out.append(0)
    js['buffers'] = [{'byteLength': len(out), 'uri': name + '.bin'}]
    open(os.path.join(out_dir, name + '.bin'), 'wb').write(bytes(out))
    json.dump(js, open(os.path.join(out_dir, name + '.gltf'), 'w'), separators=(',', ':'))
    print(name, 'bin', len(out), 'images ->', tex_prefix)

if __name__ == '__main__':
    main(*sys.argv[1:4])
