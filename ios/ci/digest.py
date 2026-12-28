"""Boils `sample` files down to what the main thread was doing in each one."""
import glob, os, re, sys

def main_thread(path):
    lines = open(path, errors="replace").read().splitlines()
    out, on = [], False
    for line in lines:
        if re.match(r"\s*\d+ Thread_", line):
            if on: break
            on = "main-thread" in line or "DispatchQueue_1" in line
        if line.startswith("Total number in stack"): break
        if on: out.append(line)
    return out

def heaviest(block):
    """Follows the branch with the most samples down to its leaf."""
    parsed = []
    for line in block:
        m = re.match(r"^([\s+!:|]*)(\d+)\s+(.*)$", line)
        if m: parsed.append((len(m[1]), int(m[2]), re.sub(r"\s+\+ [\dx a-f,.]+.*$|\s+\[0x.*$", "", m[3]).strip()))
    path, i, total = [], 0, parsed[0][1] if parsed else 0
    while i < len(parsed):
        depth, count, name = parsed[i]
        path.append((count, name))
        kids, j = [], i + 1
        while j < len(parsed) and parsed[j][0] > depth:
            if not kids or parsed[j][0] == parsed[kids[0]][0]: kids.append(j)
            j += 1
        if not kids: break
        i = max(kids, key=lambda k: parsed[k][1])
    return total, path

last = None
for path in sorted(glob.glob(sys.argv[1] + "/*.txt")):
    total, chain = heaviest(main_thread(path))
    if not chain: continue
    leaf = chain[-1][1]
    idle = any(k in leaf for k in ("mach_msg", "semaphore_wait")) and len(chain) < 16
    text = "waiting for something to do" if idle else " > ".join(n[:110] for c, n in chain[-26:] if c >= total * 0.35)
    if text != last: print(os.path.basename(path)[:6], f"({chain[-1][0]}/{total})", text, "\n")
    last = text
