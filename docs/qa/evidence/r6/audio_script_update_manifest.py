#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Inserta el bloque battle_audio en manifest.json + schema, y genera audio_cost.json.

Lee work/meta/*.json (procesado real), gen_ledger.jsonl (generación real) y prompts.json.
Consulta GET /api/v1/key para el usage final (nunca imprime la clave).
"""
import datetime
import json
import os
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = r"C:\Proyectos\gk2f"
MANIFEST = os.path.join(REPO, "content", "tsb", "art", "manifest.json")
SCHEMA = os.path.join(REPO, "content", "tsb", "schema", "art_manifest.schema.json")
EVID = os.path.join(REPO, "docs", "qa", "evidence", "r6")
KEY_FILE = r"C:\Users\horac\.ohmygame\provider-keys.json"
MODEL = "bytedance-seed/seed-audio-1-5"
ENDPOINT = "https://openrouter.ai/api/v1/audio/speech"
KEY_USAGE_BEFORE = 4.785582          # GET /api/v1/key antes de la primera llamada de audio
PROBE_USAGE_AFTER = 4.790582         # tras la sonda de 1.367 s (2 s pedidos)
PROBE_SECONDS = 131232 / (24000 * 2 * 2)
BUDGET_USD = 1.0

ORDER = [
    ("cavalry_charge_loop", "N3 · loop de carga de caballería (multitud)"),
    ("infantry_march_loop", "N3 · loop de marcha de infantería (multitud)"),
    ("arrow_volley", "N3 · one-shot de volea masiva de flechas"),
    ("arrow_impact", "N3 · one-shot de lluvia de flechas sobre escudos/tierra"),
    ("melee", "N3 · one-shot de melee (acero de muchos hombres)"),
    ("rout", "N3 · one-shot de desbandada (opcional)"),
    ("victory_trumpet", "N1 · one-shot de victoria (fanfarria medieval, SFX global de UI)"),
    ("retreat_horn", "Retirada · one-shot de corneta/llamado de retirada"),
]


def get_usage():
    key = json.load(open(KEY_FILE, encoding="utf-8"))["openrouter"]
    req = urllib.request.Request("https://openrouter.ai/api/v1/key", headers={
        "Authorization": "Bearer " + key, "Accept": "application/json",
        "User-Agent": "gk2f-r6-audio/1.0"})
    with urllib.request.urlopen(req, timeout=60) as r:
        d = json.loads(r.read().decode("utf-8", "replace"))
    return float(d["data"]["usage"])


def main():
    os.makedirs(EVID, exist_ok=True)
    prompts = json.load(open(os.path.join(HERE, "prompts.json"), encoding="utf-8"))
    ledger = {}
    for line in open(os.path.join(HERE, "gen_ledger.jsonl"), encoding="utf-8"):
        if line.strip():
            r = json.loads(line)
            ledger[r["id"]] = r
    usage_after = get_usage()
    total_usd = round(usage_after - KEY_USAGE_BEFORE, 6)
    probe_usd = round(PROBE_USAGE_AFTER - KEY_USAGE_BEFORE, 6)
    generation_usd = round(total_usd - probe_usd, 6)
    gen_seconds = round(sum(ledger[i]["raw_bytes"] / (24000 * 2 * 2) for i, _ in ORDER), 3)
    rate = generation_usd / gen_seconds

    assets = []
    for aid, role in ORDER:
        m = json.load(open(os.path.join(HERE, "work", "meta", aid + ".json"), encoding="utf-8"))
        led = ledger[aid]
        raw_s = led["raw_bytes"] / (24000 * 2 * 2)
        prompt = prompts[aid]
        is_horn = aid in ("victory_trumpet", "retreat_horn")
        a = {
            "id": aid,
            "kind": "battle_sfx",
            "role": role,
            "path": m["path"],
            "sha256": m["sha256"],
            "bytes": m["bytes"],
            "duration_s": m["duration_s"],
            "sample_rate": m["sample_rate"],
            "channels": m["channels"],
            "codec": m["codec"],
            "lufs": m["lufs"],
            "true_peak_dbfs": m["true_peak_dbfs"],
            "loop": m["loop"],
            "prompt": prompt,
            "tool": "OpenRouter POST /api/v1/audio/speech (Seed Audio 1.5) + ffmpeg 9.0.2 (ebur128/alimiter/libvorbis)",
            "model": MODEL,
            "provider": "openrouter",
            "via": "OpenRouter audio speech API: POST " + ENDPOINT + " (modelo listado en GET /api/v1/audio/speech/models)",
            "license": "Obra original generada por IA para GK2F/TSB-2; sin samples ni material de terceros; uso libre dentro del proyecto (ver docs/qa/evidence/r6/audio_report.md y audio_license.md).",
            "originality": "100 % original: prompt propio en inglés generado con Seed Audio 1.5 (ByteDance Seed vía OpenRouter); sin referencias a Koei, GK2, franquicias, artistas vivos ni obras protegidas; sin samples de terceros.",
            "created_utc": led["created_utc"],
            "approved": False,
            "batch": "r6_audio",
            "approval_note": "Pendiente de preview del usuario (approved:false hasta escucha y aprobación; GDD R6 §12).",
            "source_take": m["source_take"],
            "cost_share_usd": round(raw_s * rate, 5),
            "processing": m["process"],
        }
        if is_horn:
            a["prompt_note"] = ("El asset ES una llamada de metal solista: la coletilla se adapta a "
                                "'no voices, no speech, no background music, no drums, no other instruments' "
                                "para no anular la fanfarria/corneta; los 6 SFX de multitud llevan literalmente "
                                "'no voices, no music'.")
        if m["loop"]:
            a["processing"]["seam_check"] = m["seam_check"]
        assets.append(a)

    now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    battle_audio = {
        "campaign_id": "dos_coronas_1337",
        "title": "Audio de batalla R6 — SFX de multitud N3, trompeta de victoria N1 y corneta de retirada",
        "approved": False,
        "approval_note": ("Pendiente de preview del usuario: los 8 SFX quedan approved:false hasta que el usuario "
                          "escuche el lote y lo apruebe (GDD R6 §12). Nada de este bloque se considera aprobado."),
        "created_utc": now,
        "tool": "OpenRouter POST /api/v1/audio/speech (bytedance-seed/seed-audio-1-5) + ffmpeg 9.0.2-full_build-www.gyan.dev (ebur128/alimiter/libvorbis)",
        "model": MODEL,
        "provider": "openrouter",
        "via": ("OpenRouter audio speech API (POST https://openrouter.ai/api/v1/audio/speech). "
                "Diagnóstico GET /api/v1/audio/speech/models: HTTP 200, 54 modelos; bytedance-seed/seed-audio-1-5 "
                "es el único modelo de generación de SFX/audio (el resto son TTS)."),
        "endpoint": ENDPOINT,
        "assets_dir": "audio/sfx/",
        "pipeline": {
            "generation": {
                "model": MODEL,
                "via": "OpenRouter POST /api/v1/audio/speech",
                "request": {"model": MODEL, "input": "<prompt en inglés>"},
                "response_content_type": "audio/pcm;rate=24000;channels=2",
                "raw_format": "PCM s16le, 24 kHz, estéreo, sin cabecera",
                "takes_per_asset": 1,
                "takes_total": 8,
                "takes_discarded": 0,
                "retries": 0,
                "layering": ("No fue necesaria la técnica de capas 10–20: los 6 SFX de multitud se pidieron como "
                             "multitud y las tomas contienen eventos solapados continuos (densidad verificada por "
                             "envolvente/espectrograma; ver audio_report.md). No se generó ningún asset de individuo."),
            },
            "postproduction": {
                "ffmpeg": "9.0.2-full_build-www.gyan.dev",
                "resample": "aresample=44100:resampler=soxr:precision=28",
                "loops": ("crossfade-wrap equal-power sobre la toma de 8.0 s: cavalry_charge_loop L=7.15 s X=0.5 s; "
                          "infantry_march_loop L=7.05 s X=0.4 s (sin clic: salto de muestra en el wrap < p99 del "
                          "salto entre muestras)"),
                "one_shots": "recorte de silencio (< -48 dB), fade-in 4 ms, fade-out 30 ms, tope 3.0 s",
                "loudness": ("medición ebur128 (integrated + true peak) y ganancia lineal a -14.0 LUFS; "
                             "alimiter (limit adaptativo, level=disabled, latency=true) solo si el true peak "
                             "supera -1.0 dBFS; se re-mide el OGG final y se corrige si Vorbis desvía la loudness"),
                "encode": "libvorbis -q:a 6, 44.1 kHz, estéreo, sin metadatos heredados (-map_metadata -1)",
                "target_lufs": -14.0,
                "tolerance_lu": 1.5,
                "true_peak_max_dbfs": -1.0,
                "measured_lufs_range": [-14.2, -14.0],
            },
            "qa": {
                "test": "tests/r6/r6_audio_test.gd",
                "log": "docs/qa/evidence/r6/audio_test.log",
                "report": "docs/qa/evidence/r6/audio_report.md",
                "cost": "docs/qa/evidence/r6/audio_cost.json",
                "license_note": "docs/qa/evidence/r6/audio_license.md",
            },
        },
        "cost": {
            "currency": "USD",
            "provider": "openrouter",
            "model": MODEL,
            "rate_usd_per_second": round(rate, 7),
            "audio_seconds_generated": gen_seconds,
            "probe_seconds": round(PROBE_SECONDS, 3),
            "probe_usd": probe_usd,
            "generation_usd": generation_usd,
            "total_usd": total_usd,
            "budget_usd": BUDGET_USD,
            "within_budget": total_usd <= BUDGET_USD,
            "key_usage_before": KEY_USAGE_BEFORE,
            "key_usage_after": usage_after,
            "asset_count": len(assets),
            "takes_total": 8,
            "takes_discarded": 0,
            "method": ("Delta real de usage en GET https://openrouter.ai/api/v1/key: antes 4.785582, después "
                       "%.6f. Incluye 1 sonda de prueba (%.3f s, $%.3f) y las 8 tomas finales (%.3f s). "
                       "generation_usd = total_usd - probe_usd; coste por asset = duración cruda × tarifa efectiva "
                       "(≈ $0.0025/s)." % (usage_after, PROBE_SECONDS, probe_usd, gen_seconds)),
            "note": ("Sin reintentos ni tomas descartadas. Presupuesto de audio ≤ $1 respetado con amplio margen; "
                     "no se usó la alternativa gratuita (CC0/síntesis) porque el modelo recomendado estaba disponible."),
        },
        "assets": assets,
    }

    manifest = json.load(open(MANIFEST, encoding="utf-8"))
    manifest["battle_audio"] = battle_audio
    with open(MANIFEST, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")

    schema = json.load(open(SCHEMA, encoding="utf-8"))
    schema["properties"]["battle_audio"] = build_schema()
    with open(SCHEMA, "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(schema, indent=2, ensure_ascii=False) + "\n")

    cost = {
        "phase": "R6 audio",
        "created_utc": now,
        "provider": "openrouter",
        "endpoint": ENDPOINT,
        "model": MODEL,
        "models_diagnostic": {
            "url": "https://openrouter.ai/api/v1/audio/speech/models",
            "http_status": 200,
            "model_count": 54,
            "seed_audio_1_5_available": True,
            "note": "bytedance-seed/seed-audio-1-5 es el único modelo de generación de SFX/audio; el resto son TTS (voces).",
        },
        "budget_usd": BUDGET_USD,
        "rate_usd_per_second": round(rate, 7),
        "key_usage_before": KEY_USAGE_BEFORE,
        "probe_usage_after": PROBE_USAGE_AFTER,
        "key_usage_after": usage_after,
        "probe_seconds": round(PROBE_SECONDS, 3),
        "probe_usd": probe_usd,
        "generation_seconds": gen_seconds,
        "generation_usd": generation_usd,
        "total_usd": total_usd,
        "total_usd_key_delta": round(usage_after - KEY_USAGE_BEFORE, 6),
        "within_budget": total_usd <= BUDGET_USD,
        "assets": [
            {"id": a["id"], "duration_s": a["duration_s"], "raw_seconds": round(ledger[a["id"]]["raw_bytes"] / 96000, 3),
             "cost_share_usd": a["cost_share_usd"], "takes": 1, "discarded": 0}
            for a in assets
        ],
        "alternative_used": None,
        "method": battle_audio["cost"]["method"],
    }
    with open(os.path.join(EVID, "audio_cost.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(cost, f, indent=2, ensure_ascii=False)
        f.write("\n")
    # prompts + ledger como evidencia
    with open(os.path.join(EVID, "audio_prompts.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"model": MODEL, "endpoint": ENDPOINT, "prompts": prompts}, f, indent=2, ensure_ascii=False)
        f.write("\n")
    with open(os.path.join(EVID, "audio_generation_ledger.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump({"key_usage_before": KEY_USAGE_BEFORE, "key_usage_after": usage_after,
                   "probe": {"raw_bytes": 131232, "seconds": round(PROBE_SECONDS, 3), "cost_usd": probe_usd},
                   "calls": [ledger[i] for i, _ in ORDER]}, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print("manifest assets:", len(manifest["assets"]), "video_intro:", len(manifest["video_intro"]["assets"]),
          "transferred:", len(manifest["transferred"]), "battle_audio:", len(assets))
    print("cost total:", total_usd, "generation:", generation_usd, "probe:", probe_usd, "rate:", round(rate, 7))


def build_schema():
    return {
        "type": "object",
        "additionalProperties": False,
        "required": ["campaign_id", "approved", "approval_note", "created_utc", "tool", "model",
                     "provider", "via", "pipeline", "cost", "assets"],
        "properties": {
            "campaign_id": {"const": "dos_coronas_1337"},
            "title": {"type": "string"},
            "approved": {"type": "boolean"},
            "approval_note": {"type": "string", "minLength": 10},
            "created_utc": {"type": "string", "minLength": 10},
            "tool": {"type": "string", "minLength": 1},
            "model": {"type": "string", "minLength": 1},
            "provider": {"type": "string", "minLength": 1},
            "via": {"type": "string", "minLength": 1},
            "endpoint": {"type": "string", "minLength": 1},
            "assets_dir": {"type": "string", "minLength": 1},
            "pipeline": {"type": "object"},
            "cost": {
                "type": "object",
                "additionalProperties": False,
                "required": ["currency", "total_usd", "key_usage_before", "key_usage_after", "asset_count"],
                "properties": {
                    "currency": {"const": "USD"},
                    "provider": {"type": "string"},
                    "model": {"type": "string"},
                    "rate_usd_per_second": {"type": "number", "minimum": 0},
                    "audio_seconds_generated": {"type": "number", "minimum": 0},
                    "probe_seconds": {"type": "number", "minimum": 0},
                    "probe_usd": {"type": "number", "minimum": 0},
                    "generation_usd": {"type": "number", "minimum": 0},
                    "total_usd": {"type": "number", "minimum": 0},
                    "budget_usd": {"type": "number", "minimum": 0},
                    "within_budget": {"type": "boolean"},
                    "key_usage_before": {"type": "number", "minimum": 0},
                    "key_usage_after": {"type": "number", "minimum": 0},
                    "asset_count": {"type": "integer", "minimum": 0},
                    "takes_total": {"type": "integer", "minimum": 0},
                    "takes_discarded": {"type": "integer", "minimum": 0},
                    "method": {"type": "string", "minLength": 10},
                    "note": {"type": "string"},
                },
            },
            "assets": {
                "type": "array",
                "minItems": 8,
                "maxItems": 8,
                "items": {
                    "type": "object",
                    "additionalProperties": False,
                    "required": ["id", "kind", "path", "sha256", "bytes", "duration_s", "sample_rate",
                                 "channels", "lufs", "loop", "prompt", "tool", "model", "provider", "via",
                                 "license", "originality", "created_utc", "approved", "batch"],
                    "properties": {
                        "id": {"type": "string", "minLength": 1},
                        "kind": {"const": "battle_sfx"},
                        "role": {"type": "string", "minLength": 1},
                        "path": {"type": "string", "pattern": "^audio/sfx/[a-z_]+\\.ogg$"},
                        "sha256": {"type": "string", "pattern": "^[0-9a-f]{64}$"},
                        "bytes": {"type": "integer", "minimum": 1},
                        "duration_s": {"type": "number", "minimum": 0},
                        "sample_rate": {"const": 44100},
                        "channels": {"const": 2},
                        "codec": {"const": "vorbis"},
                        "lufs": {"type": "number"},
                        "true_peak_dbfs": {"type": "number"},
                        "loop": {"type": "boolean"},
                        "prompt": {"type": "string", "minLength": 10},
                        "prompt_note": {"type": "string"},
                        "tool": {"type": "string", "minLength": 1},
                        "model": {"type": "string", "minLength": 1},
                        "provider": {"type": "string", "minLength": 1},
                        "via": {"type": "string", "minLength": 1},
                        "license": {"type": "string", "minLength": 10},
                        "originality": {"type": "string", "minLength": 10},
                        "created_utc": {"type": "string", "minLength": 10},
                        "approved": {"type": "boolean"},
                        "batch": {"const": "r6_audio"},
                        "approval_note": {"type": "string"},
                        "source_take": {"type": "integer", "minimum": 1},
                        "cost_share_usd": {"type": "number", "minimum": 0},
                        "processing": {"type": "object"},
                    },
                },
            },
        },
    }


if __name__ == "__main__":
    main()
