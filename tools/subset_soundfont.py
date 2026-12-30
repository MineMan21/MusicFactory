#!/usr/bin/env python3
"""Cut a few presets out of a big SF2 so it's small enough to keep in the repo.

usage: subset_soundfont.py in.sf2 out.sf2 BANK:PRESET [BANK:PRESET ...]
"""
import struct
import sys

PHDR, BAG, MOD, GEN, INST, SHDR = "<20sHHHIII", "<HH", "<HHhHH", "<HH", "<20sH", "<20sIIIIIBbHH"
GEN_INSTRUMENT, GEN_SAMPLE = 41, 53
PAD = 46  # Silent frames the SF2 spec wants after each sample.


def chunks(data, start, end):
    while start + 8 <= end:
        tag, size = struct.unpack_from("<4sI", data, start)
        yield tag, start + 8, size
        start += 8 + size + (size & 1)


def records(data, fmt):
    return [list(r) for r in struct.iter_unpack(fmt, data)]


def chunk(tag, body):
    return tag + struct.pack("<I", len(body)) + body + b"\0" * (len(body) & 1)


def copy_zones(src, first, last, dst, link_gen, link_map):
    """Copy bags [first, last) with their generators and modulators."""
    bags, gens, mods = src
    out_bags, out_gens, out_mods = dst
    for b in range(first, last):
        out_bags.append([len(out_gens), len(out_mods)])
        for op, amount in gens[bags[b][0]:bags[b + 1][0]]:
            out_gens.append([op, link_map(amount) if op == link_gen else amount])
        out_mods.extend(mods[bags[b][1]:bags[b + 1][1]])


def main():
    src_path, out_path, *wanted = sys.argv[1:]
    wanted = [tuple(map(int, w.split(":"))) for w in wanted]
    data = open(src_path, "rb").read()
    lists = {data[p:p + 4]: (p + 4, p + n) for t, p, n in chunks(data, 12, len(data)) if t == b"LIST"}
    pdta = {t: data[p:p + n] for t, p, n in chunks(data, *lists[b"pdta"])}
    smpl = next(p for t, p, n in chunks(data, *lists[b"sdta"]) if t == b"smpl")
    phdr, inst, shdr = records(pdta[b"phdr"], PHDR), records(pdta[b"inst"], INST), records(pdta[b"shdr"], SHDR)
    pzones = [records(pdta[b"pbag"], BAG), records(pdta[b"pgen"], GEN), records(pdta[b"pmod"], MOD)]
    izones = [records(pdta[b"ibag"], BAG), records(pdta[b"igen"], GEN), records(pdta[b"imod"], MOD)]

    inst_ids, sample_ids = [], []

    def remember(ids):
        def link(old):
            if old not in ids:
                ids.append(old)
            return ids.index(old)
        return link

    new_p, new_i = ([], [], []), ([], [], [])
    out_phdr, out_inst, out_shdr, audio = [], [], [], bytearray()
    for i, p in enumerate(phdr[:-1]):
        if (p[2], p[1]) in wanted:
            out_phdr.append(p[:3] + [len(new_p[0])] + p[4:])
            copy_zones(pzones, p[3], phdr[i + 1][3], new_p, GEN_INSTRUMENT, remember(inst_ids))
    if len(out_phdr) != len(wanted):
        sys.exit("some presets were not found")
    for old in inst_ids:
        out_inst.append([inst[old][0], len(new_i[0])])
        copy_zones(izones, inst[old][1], inst[old + 1][1], new_i, GEN_SAMPLE, remember(sample_ids))
    for old in sample_ids:  # Grows while stereo partners are found.
        s = shdr[old]
        link = 0
        if s[9] & 0x7FFF in (2, 4):
            link = remember(sample_ids)(s[8])
        move = len(audio) // 2 - s[1]
        audio += data[smpl + s[1] * 2:smpl + s[2] * 2] + b"\0" * (PAD * 2)
        out_shdr.append([s[0]] + [v + move for v in s[1:5]] + s[5:8] + [link, s[9]])

    out_phdr.append([b"EOP", 0, 0, len(new_p[0]), 0, 0, 0])
    out_inst.append([b"EOI", len(new_i[0])])
    out_shdr.append([b"EOS"] + [0] * 9)
    for bags, gens, mods in (new_p, new_i):
        bags.append([len(gens), len(mods)])
        gens.append([0, 0])
        mods.append([0] * 5)

    def pack(tag, fmt, rows):
        return chunk(tag, b"".join(struct.pack(fmt, *r) for r in rows))

    info = data[slice(*lists[b"INFO"])]
    body = b"sfbk" + chunk(b"LIST", b"INFO" + info) + chunk(b"LIST", b"sdta" + chunk(b"smpl", bytes(audio)))
    body += chunk(b"LIST", b"pdta" + pack(b"phdr", PHDR, out_phdr) + pack(b"pbag", BAG, new_p[0])
                  + pack(b"pmod", MOD, new_p[2]) + pack(b"pgen", GEN, new_p[1]) + pack(b"inst", INST, out_inst)
                  + pack(b"ibag", BAG, new_i[0]) + pack(b"imod", MOD, new_i[2]) + pack(b"igen", GEN, new_i[1])
                  + pack(b"shdr", SHDR, out_shdr))
    open(out_path, "wb").write(chunk(b"RIFF", body))
    print(f"{out_path}: {len(out_phdr) - 1} presets, {len(sample_ids)} samples, {len(body) / 1e6:.1f} MB")


main()
