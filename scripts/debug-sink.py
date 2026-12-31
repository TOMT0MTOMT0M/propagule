# Faux débogueur : accepte la connexion de Godot (--remote-debug) et jette ce qu'il envoie,
# pour que le moteur active ses profileurs (ServersDebugger n'existe qu'avec un débogueur).
# `debug-sink.py <port> <fichier.json>` garde en plus le bilan du profileur de scripts du moteur
# (messages `servers:function_signature` et `servers:profile_total`) : une ligne par fonction.
import json, socket, struct, sys

port = int(sys.argv[1]) if len(sys.argv) > 1 else 6017
out = sys.argv[2] if len(sys.argv) > 2 else None


def decode(data, at):
    """Un Variant de Godot 4 (`marshalls.cpp`), les seuls types que ces messages portent."""
    head = struct.unpack_from("<I", data, at)[0]
    kind, wide, at = head & 0xFF, head >> 16 & 1, at + 4
    if kind == 0:
        return None, at
    if kind == 1:
        return struct.unpack_from("<I", data, at)[0] != 0, at + 4
    if kind in (2, 3):
        form = ("<q" if wide else "<i") if kind == 2 else ("<d" if wide else "<f")
        return struct.unpack_from(form, data, at)[0], at + struct.calcsize(form)
    if kind in (4, 21):
        size = struct.unpack_from("<I", data, at)[0]
        return data[at + 4 : at + 4 + size].decode("utf-8", "replace"), at + 4 + (size + 3) // 4 * 4
    if kind == 28:
        count, at, items = struct.unpack_from("<I", data, at)[0] & 0x7FFFFFFF, at + 4, []
        for _ in range(count):
            item, at = decode(data, at)
            items.append(item)
        return items, at
    raise ValueError("variant type %d" % kind)


names = {}


def read(packet):
    if b"servers:function_signature" in packet[:80]:
        name, number = decode(packet, 0)[0][-1][:2]
        names[number] = name
    elif b"servers:profile_total" in packet[:80]:
        d = decode(packet, 0)[0][-1]
        at = 6
        servers, at = d[at], at + 1
        for _ in range(servers):
            at += 2 + d[at + 1]
        size, at = d[at], at + 1
        rows = [d[k : k + 5] for k in range(at, at + size, 5)]
        table = [{"name": names.get(r[0], str(r[0])), "calls": r[1], "self": r[2], "total": r[3]} for r in rows]
        with open(out, "w", encoding="utf-8") as f:
            json.dump(table, f, ensure_ascii=False, indent=0)


s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", port)); s.listen(1); s.settimeout(120)
try:
    c, _ = s.accept()
    kept = b""
    while chunk := c.recv(1 << 20):
        if not out:
            continue
        kept += chunk
        while len(kept) >= 4 and len(kept) >= 4 + (size := struct.unpack_from("<I", kept)[0]):
            packet, kept = kept[4 : 4 + size], kept[4 + size :]
            try:
                read(packet)
            except Exception as e:
                print("debug-sink:", repr(e), file=sys.stderr, flush=True)
except Exception:
    pass
