#!/usr/bin/env python3
"""Rewrite aggregate reference targets in a FIRRTL annotation file to their
LowFIRRTL (flattened) names, e.g. ~Top|Mod>io.a.b[2] -> ~Top|Mod>io_a_b_2.

Needed when the Scala FIRRTL compiler lowers to LowFIRRTL (SFC_LEVEL=low) but
leaves annotation targets in aggregate form, which newer firtool rejects."""
import json, re, sys

def lower(t):
    if not isinstance(t, str) or '>' not in t:
        return t
    head, ref = t.split('>', 1)
    ref = re.sub(r'\[(\d+)\]', r'_\1', ref).replace('.', '_')
    return head + '>' + ref

def walk(x):
    if isinstance(x, dict):
        return {k: (lower(v) if k in ('target', 'source', 'sink') else walk(v)) for k, v in x.items()}
    if isinstance(x, list):
        return [walk(v) for v in x]
    return x

path = sys.argv[1]
data = json.load(open(path))
# DontTouch annotations on (now flattened) aggregates cannot be resolved after SFC lowering; they only
# protect debug-only signals from DCE, so drop them in the low path.
data = [a for a in data if a.get('class') != 'firrtl.transforms.DontTouchAnnotation']
json.dump(walk(data), open(path, 'w'), indent=1)
