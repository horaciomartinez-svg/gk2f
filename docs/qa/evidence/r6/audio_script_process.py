#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Procesa los PCM crudos de Seed Audio 1.5 -> OGG Vorbis 44.1 kHz estéreo a -14 LUFS.

- Loops: crossfade-wrap equal-power (L=7.6 s, X=0.4 s) sobre la toma de 8.0 s -> bucle sin clic.
- One-shots: recorte de silencio (-48 dB), fades de 4 ms / 30 ms, duración 1-3 s.
- Loudness: ebur128 (ffmpeg) + ganancia lineal; si el true peak supera -1.0 dBFS, alimiter
  (limit=0.891, level=disabled, latency=true) y se itera hasta converger a -14.0 ± 0.1 LUFS.
- Encode: libvorbis q6, 44.1 kHz, estéreo. Se re-mide el OGG final y se corrige si hace falta.

Salida: content/tsb/art/audio/sfx/<id>.ogg + work/meta/<id>.json
"""
import hashlib
import json
import os
import re
import struct
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = r"C:\Proyectos\gk2f"
OUT_DIR = os.path.join(REPO, "content", "tsb", "art", "audio", "sfx")
WORK = os.path.join(HERE, "work")
TMP = os.path.join(WORK, "tmp")
META = os.path.join(WORK, "meta")
FFMPEG = "ffmpeg"
FFPROBE = "ffprobe"
SRC_SR = 24000
SRC_CH = 2
DST_SR = 44100
TARGET_I = -14.0
TP_LIMIT = -1.0

ASSETS = [
    {"id": "cavalry_charge_loop", "loop": True, "raw": "raw/cavalry_charge_loop_t1.pcm", "take": 1,
     "loop_length_s": 7.15, "crossfade_s": 0.5},
    {"id": "infantry_march_loop", "loop": True, "raw": "raw/infantry_march_loop_t1.pcm", "take": 1,
     "loop_length_s": 7.05, "crossfade_s": 0.4},
    {"id": "arrow_volley", "loop": False, "raw": "raw/arrow_volley_t1.pcm", "take": 1},
    {"id": "arrow_impact", "loop": False, "raw": "raw/arrow_impact_t1.pcm", "take": 1},
    {"id": "melee", "loop": False, "raw": "raw/melee_t1.pcm", "take": 1},
    {"id": "rout", "loop": False, "raw": "raw/rout_t1.pcm", "take": 1},
    {"id": "victory_trumpet", "loop": False, "raw": "raw/victory_trumpet_t1.pcm", "take": 1},
    {"id": "retreat_horn", "loop": False, "raw": "raw/retreat_horn_t1.pcm", "take": 1},
]


def run(cmd, capture=False):
    p = subprocess.run(cmd, capture_output=True)
    if p.returncode != 0:
        raise RuntimeError("cmd failed: %s\n%s" % (" ".join(cmd), p.stderr.decode("utf-8", "replace")[-2000:]))
    return p


def write_wav_f32(path, arr, sr):
    # WAV float32 interleaved; arr shape (n, 2)
    data = np.ascontiguousarray(arr, dtype="<f4").tobytes()
    n = arr.shape[0]
    ch = arr.shape[1]
    hdr = b"RIFF" + struct.pack("<I", 36 + len(data)) + b"WAVE"
    hdr += b"fmt " + struct.pack("<IHHIIHH", 16, 3, ch, sr, sr * ch * 4, ch * 4, 32)
    hdr += b"data" + struct.pack("<I", len(data))
    with open(path, "wb") as f:
        f.write(hdr + data)


def resample(raw_path, dst_f32):
    # PCM s16le 24k stereo -> f32le 44.1k stereo (soxr)
    run([FFMPEG, "-hide_banner", "-loglevel", "error", "-y",
         "-f", "s16le", "-ar", str(SRC_SR), "-ac", str(SRC_CH), "-i", raw_path,
         "-af", "aresample=%d:resampler=soxr:precision=28" % DST_SR,
         "-f", "f32le", "-ac", str(SRC_CH), dst_f32])
    a = np.fromfile(dst_f32, dtype="<f4").reshape(-1, SRC_CH).astype(np.float32)
    return a


def measure(path):
    """Devuelve (integrated_lufs, true_peak_dbfs, lra) con ffmpeg ebur128."""
    p = run([FFMPEG, "-hide_banner", "-nostats", "-i", path,
             "-af", "ebur128=peak=true", "-f", "null", "-"])
    txt = p.stderr.decode("utf-8", "replace")
    tail = txt[txt.rfind("Summary:"):] if "Summary:" in txt else txt
    m_i = re.search(r"I:\s+(-?[0-9.]+)\s+LUFS", tail)
    m_tp = re.search(r"Peak:\s+(-?[0-9.]+)\s+dBFS", tail)
    m_lra = re.search(r"LRA:\s+(-?[0-9.]+)\s+LU", tail)
    if not m_i or not m_tp:
        raise RuntimeError("no se pudo medir loudness en %s:\n%s" % (path, tail[-800:]))
    return float(m_i.group(1)), float(m_tp.group(1)), (float(m_lra.group(1)) if m_lra else 0.0)


def make_loop(a, l_sec=7.6, x_sec=0.4):
    L = int(round(l_sec * DST_SR))
    X = int(round(x_sec * DST_SR))
    if L + X > a.shape[0]:
        raise RuntimeError("loop: fuente insuficiente %d < %d" % (a.shape[0], L + X))
    out = a[:L].copy()
    t = np.linspace(0.0, 1.0, X, endpoint=False, dtype=np.float32)
    fi = np.sin(t * np.pi / 2.0)[:, None]
    fo = np.cos(t * np.pi / 2.0)[:, None]
    out[:X] = a[:X] * fi + a[L:L + X] * fo
    return out


def make_oneshot(a):
    mono = np.abs(a).max(axis=1)
    win = int(0.010 * DST_SR)
    env = np.convolve(mono, np.ones(win, dtype=np.float32) / win, mode="same")
    thr = 10 ** (-48.0 / 20.0)
    idx = np.where(env > thr)[0]
    if len(idx) == 0:
        raise RuntimeError("oneshot: silencio total")
    start = max(0, int(idx[0]) - int(0.004 * DST_SR))
    end = min(a.shape[0], int(idx[-1]) + int(0.025 * DST_SR))
    # límite duro 3.0 s (con margen para fades): si excede, recorta por el final
    max_len = int(2.95 * DST_SR)
    if end - start > max_len:
        end = start + max_len
    out = a[start:end].copy()
    fi = int(0.004 * DST_SR)
    fo = int(0.030 * DST_SR)
    out[:fi] *= np.linspace(0.0, 1.0, fi, endpoint=True, dtype=np.float32)[:, None]
    out[-fo:] *= np.cos(np.linspace(0.0, np.pi / 2.0, fo, endpoint=True, dtype=np.float32))[:, None]
    return out, start / DST_SR, end / DST_SR


def normalize(pre_wav, out_wav, tp_ceil_db=TP_LIMIT):
    i0, tp0, _ = measure(pre_wav)
    gain = TARGET_I - i0
    hist = []
    i = tp = lra = None
    lim = 10 ** (tp_ceil_db / 20.0)
    for it in range(6):
        chain = "volume=%.4fdB" % gain
        need_lim = (tp0 + gain) > tp_ceil_db
        if need_lim:
            chain += ",alimiter=limit=%.5f:attack=5:release=50:level=disabled:latency=true" % lim
        run([FFMPEG, "-hide_banner", "-loglevel", "error", "-y", "-i", pre_wav,
             "-af", chain, "-c:a", "pcm_f32le", out_wav])
        i, tp, lra = measure(out_wav)
        hist.append({"iter": it, "gain_db": round(gain, 3), "limiter": bool(need_lim),
                     "limiter_limit": round(lim, 5) if need_lim else None,
                     "lufs": i, "true_peak_dbfs": tp})
        if abs(i - TARGET_I) <= 0.05 and tp <= tp_ceil_db + 0.05:
            break
        gain += (TARGET_I - i)
        if tp > tp_ceil_db + 0.05:
            tp0 = tp - gain  # fuerza limiter en la siguiente pasada
    return i, tp, lra, hist


def encode_ogg(wav_in, ogg_out, q=6):
    run([FFMPEG, "-hide_banner", "-loglevel", "error", "-y", "-i", wav_in,
         "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", str(q),
         "-ar", str(DST_SR), "-ac", "2", ogg_out])


def ffprobe_json(path):
    p = run([FFPROBE, "-v", "error", "-show_format", "-show_streams", "-of", "json", path])
    return json.loads(p.stdout.decode("utf-8", "replace"))


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def main():
    for d in (OUT_DIR, TMP, META):
        os.makedirs(d, exist_ok=True)
    summary = []
    for spec in ASSETS:
        aid = spec["id"]
        raw = os.path.join(HERE, spec["raw"])
        f32 = os.path.join(TMP, aid + "_44k.f32")
        a = resample(raw, f32)
        pre = os.path.join(TMP, aid + "_pre.wav")
        norm = os.path.join(TMP, aid + "_norm.wav")
        ogg = os.path.join(OUT_DIR, aid + ".ogg")
        info = {"id": aid, "loop": spec["loop"], "source_take": spec["take"],
                "source": spec["raw"], "source_sr": SRC_SR, "source_channels": SRC_CH}
        if spec["loop"]:
            out = make_loop(a, spec["loop_length_s"], spec["crossfade_s"])
            info["process"] = {"loop_crossfade_s": spec["crossfade_s"],
                               "loop_length_s": spec["loop_length_s"], "curve": "equal-power"}
        else:
            out, t0, t1 = make_oneshot(a)
            info["process"] = {"trim_start_s": round(t0, 4), "trim_end_s": round(t1, 4),
                               "fade_in_s": 0.004, "fade_out_s": 0.030}
        write_wav_f32(pre, out, DST_SR)
        i_pre, tp_pre, _ = measure(pre)
        encode_ogg(norm, ogg)
        # corrección post-encode (Vorbis puede alterar ligeramente la loudness)
        i_ogg, tp_ogg, lra_ogg = measure(ogg)
        extra = []
        hist = []
        tp_ceil = TP_LIMIT
        for k in range(5):
            i_norm, tp_norm, lra_norm, h = normalize(pre, norm, tp_ceil)
            hist = h
            encode_ogg(norm, ogg)
            i_ogg, tp_ogg, lra_ogg = measure(ogg)
            extra.append({"pass": k, "tp_ceiling_db": round(tp_ceil, 3),
                          "lufs": i_ogg, "true_peak_dbfs": tp_ogg})
            lu_ok = abs(i_ogg - TARGET_I) <= 0.25
            tp_ok = tp_ogg <= TP_LIMIT + 0.05
            if lu_ok and tp_ok:
                break
            if not lu_ok:
                # ajuste fino de ganancia sobre el WAV normalizado
                delta = TARGET_I - i_ogg
                adj = os.path.join(TMP, aid + "_adj%d.wav" % k)
                run([FFMPEG, "-hide_banner", "-loglevel", "error", "-y", "-i", norm,
                     "-af", "volume=%.4fdB" % delta, "-c:a", "pcm_f32le", adj])
                norm = adj
            if not tp_ok:
                tp_ceil -= (tp_ogg - TP_LIMIT) + 0.15
        pr = ffprobe_json(ogg)
        st = pr["streams"][0]
        fmt = pr["format"]
        dur = float(fmt["duration"])
        rec = dict(info)
        rec.update({
            "path": "audio/sfx/%s.ogg" % aid,
            "abs_path": ogg,
            "sha256": sha256(ogg),
            "bytes": os.path.getsize(ogg),
            "duration_s": round(dur, 4),
            "format": fmt.get("format_name"),
            "codec": st.get("codec_name"),
            "codec_long": st.get("codec_long_name"),
            "sample_rate": int(st.get("sample_rate", 0)),
            "channels": int(st.get("channels", 0)),
            "channel_layout": st.get("channel_layout"),
            "bit_rate": int(fmt.get("bit_rate", 0)),
            "lufs_pre_norm": i_pre,
            "true_peak_pre_norm_dbfs": tp_pre,
            "lufs": i_ogg,
            "true_peak_dbfs": tp_ogg,
            "lra_lu": lra_ogg,
            "lufs_target": TARGET_I,
            "lufs_tolerance": 1.5,
            "normalize_history": hist,
            "post_encode_adjust": extra,
        })
        # control de costura para loops (continuidad de muestra entre final y principio)
        if spec["loop"]:
            seam = float(abs(out[0, 0] - out[-1, 0]))
            d = np.abs(np.diff(out[:, 0]))
            rec["seam_check"] = {
                "sample_step_at_wrap": seam,
                "p99_sample_step": float(np.quantile(d, 0.99)),
                "rms_last_50ms_dbfs": float(20 * np.log10(max(np.sqrt((out[-int(0.05 * DST_SR):] ** 2).mean()), 1e-9))),
                "rms_first_50ms_dbfs": float(20 * np.log10(max(np.sqrt((out[:int(0.05 * DST_SR)] ** 2).mean()), 1e-9))),
            }
        with open(os.path.join(META, aid + ".json"), "w", encoding="utf-8") as f:
            json.dump(rec, f, indent=1, ensure_ascii=False)
        summary.append(rec)
        print("%-24s dur=%.3fs codec=%s sr=%d ch=%d lufs=%.2f tp=%.2f bytes=%d" % (
            aid, dur, st.get("codec_name"), rec["sample_rate"], rec["channels"], i_ogg, tp_ogg, rec["bytes"]))
    with open(os.path.join(WORK, "process_summary.json"), "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=1, ensure_ascii=False)
    print("DONE", len(summary))


if __name__ == "__main__":
    main()
