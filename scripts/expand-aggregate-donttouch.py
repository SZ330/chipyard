#!/usr/bin/env python3
"""
Expand DontTouchAnnotations that target a non-passive aggregate *port* (or a
non-passive sub-bundle of a port) into one DontTouchAnnotation per ground leaf.

Why: newer firtool releases (e.g. CIRCT firtool-1.65.0) leave a DontTouch on a
non-passive (mixed-flip) port aggregate as an annotation, and LowerTypes then
fails with
  "Port [...] should be subdivided, but cannot be because of annotations
   [firrtl.transforms.DontTouchAnnotation] on a bundle".
firtool 1.30.0 (the version pinned in conda-reqs) accepted these.

dontTouch(aggregate) is defined as dontTouch on every ground element (this is
exactly what the Scala FIRRTL compiler's LowerTypes does with the annotation),
so the expansion does not change the generated design. Targets that are not
ports, that are ground, or that are passive aggregates are passed through
unchanged; every other annotation is passed through unchanged and in order.
"""

import argparse
import json
import re
import sys

GROUND_RE = re.compile(r"^(UInt|SInt|Clock|Reset|AsyncReset|Analog|Fixed|Interval)\b")


def tokenize(s):
    toks = []
    i = 0
    while i < len(s):
        c = s[i]
        if c.isspace():
            i += 1
        elif c in "{}:,[]":
            toks.append(c)
            i += 1
        else:
            j = i
            depth = 0
            # ground types may carry <..> (and Fixed/Interval <..><<..>>) params
            while j < len(s) and (depth > 0 or (not s[j].isspace() and s[j] not in "{}:,[]")):
                if s[j] == "<":
                    depth += 1
                elif s[j] == ">":
                    depth -= 1
                j += 1
            toks.append(s[i:j])
            i = j
    return toks


class Parser:
    """Type := Ground | '{' [Field {',' Field}] '}' | Type '[' n ']'
    Field := ['flip'] name ':' Type
    Returned type tree: ('ground',) | ('bundle', [(name, flip, T)]) | ('vec', n, T)"""

    def __init__(self, toks):
        self.t = toks
        self.p = 0

    def peek(self):
        return self.t[self.p] if self.p < len(self.t) else None

    def eat(self, tok=None):
        v = self.peek()
        if tok is not None and v != tok:
            raise ValueError(f"expected {tok!r}, got {v!r} at token {self.p}")
        self.p += 1
        return v

    def parse_type(self):
        if self.peek() == "{":
            self.eat("{")
            fields = []
            while self.peek() != "}":
                flip = False
                if self.peek() == "flip" and self.t[self.p + 1] != ":":
                    self.eat()
                    flip = True
                name = self.eat()
                self.eat(":")
                fields.append((name, flip, self.parse_type()))
                if self.peek() == ",":
                    self.eat(",")
            self.eat("}")
            ty = ("bundle", fields)
        else:
            g = self.eat()
            if not GROUND_RE.match(g):
                raise ValueError(f"unknown ground type {g!r}")
            ty = ("ground",)
        while self.peek() == "[":
            self.eat("[")
            n = int(self.eat())
            self.eat("]")
            ty = ("vec", n, ty)
        return ty


def is_passive(ty):
    if ty[0] == "ground":
        return True
    if ty[0] == "vec":
        return is_passive(ty[2])
    return all((not flip) and is_passive(t) for (_, flip, t) in ty[1])


def leaves(ref, ty):
    if ty[0] == "ground":
        yield ref
    elif ty[0] == "vec":
        for i in range(ty[1]):
            yield from leaves(f"{ref}[{i}]", ty[2])
    else:
        for (name, _, t) in ty[1]:
            yield from leaves(f"{ref}.{name}", t)


def split_ref(ref):
    # "io.out[3].bits" -> ["io", "out", 3, "bits"]
    parts = []
    for m in re.finditer(r"([^.\[\]]+)|\[(\d+)\]", ref):
        parts.append(int(m.group(2)) if m.group(2) is not None else m.group(1))
    return parts


def subtype(ty, path):
    for p in path:
        if isinstance(p, int):
            if ty[0] != "vec":
                return None
            ty = ty[2]
        else:
            if ty[0] != "bundle":
                return None
            match = [t for (n, _, t) in ty[1] if n == p]
            if not match:
                return None
            ty = match[0]
    return ty


MODULE_RE = re.compile(r"^  (ext)?module (\S+) :")
PORT_RE = re.compile(r"^    (input|output) (\S+) : (.*)$")


def read_port_types(fir_path, wanted):
    """Return {module: {port: type}} for the modules in `wanted` only."""
    ports = {}
    cur = None
    with open(fir_path) as f:
        for line in f:
            m = MODULE_RE.match(line)
            if m:
                cur = m.group(2) if m.group(2) in wanted else None
                if cur is not None:
                    ports[cur] = {}
                continue
            if cur is None:
                continue
            p = PORT_RE.match(line)
            if p:
                tystr = re.sub(r"\s*@\[.*$", "", p.group(3))
                ports[cur][p.group(2)] = Parser(tokenize(tystr)).parse_type()
            elif line.strip() and not line.startswith("    defname") and not line.startswith("    parameter"):
                # ports are always emitted first; stop scanning this module
                cur = None
    return ports


TARGET_RE = re.compile(r"^~([^|]+)\|([^>/:]+)>(.+)$")
DT = "firrtl.transforms.DontTouchAnnotation"


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--in-fir", required=True)
    ap.add_argument("--in-anno", required=True)
    ap.add_argument("--out-anno", required=True)
    args = ap.parse_args()

    with open(args.in_anno) as f:
        annos = json.load(f)

    wanted = set()
    for a in annos:
        if a.get("class") == DT:
            m = TARGET_RE.match(a.get("target", ""))
            if m:
                wanted.add(m.group(2))
    port_types = read_port_types(args.in_fir, wanted)

    out, seen, expanded = [], set(), 0
    for a in annos:
        if a.get("class") != DT:
            out.append(a)
            continue
        new_targets = [a["target"]]
        m = TARGET_RE.match(a["target"])
        if m:
            circuit, mod, ref = m.groups()
            path = split_ref(ref)
            pty = port_types.get(mod, {}).get(path[0]) if path else None
            ty = subtype(pty, path[1:]) if pty is not None else None
            if ty is not None and ty[0] != "ground" and not is_passive(ty):
                new_targets = [f"~{circuit}|{mod}>{leaf}" for leaf in leaves(ref, ty)]
                expanded += 1
        for t in new_targets:
            if t not in seen:
                seen.add(t)
                out.append({"class": DT, "target": t})

    with open(args.out_anno, "w") as f:
        json.dump(out, f, indent=2)
    print(f"[expand-aggregate-donttouch] expanded {expanded} non-passive aggregate port DontTouch "
          f"annotation(s); {len(annos)} -> {len(out)} annotations", file=sys.stderr)


if __name__ == "__main__":
    main()
