# Auditoría de arte — Encargo «Retratos genéricos de corte» (pool por reino)

**Fecha de cierre:** 2026-12-29 (America/Mexico_City). **Base:** tag `gk2f-r4` (commit `fda1c56881867f9226f03c8e59d73082ebd9b6b2`). **Encargo:** `docs/gdd/prompt_DSH_GK2F_R4_retratos_corte_v1.md`.
**Estado:** **COMPLETADO — 140/140 retratos generados, aprobados y verificados.** Commit de cierre en `main` **sin tag nuevo** (el siguiente tag previsto es `gk2f-r5`); el hash de cierre es el del commit que incorpora este archivo (`git log -1 --format=%H`). **No se cableó la UI** (no aprobado por el usuario).

## 1. Decisión y alcance

- **Objetivo:** pool de retratos genéricos de corte, 10 roles × 14 facciones = **140 retratos** de 256×256 PNG, con vestuario/rasgos de la cultura y acento del color de la facción, coherentes con el retrato TSB de su soberano. Sustituyen conceptualmente a los placeholders de iniciales de R4; el cableado en UI era opcional y **no se hizo** porque el usuario no lo pidió (ni se tocó `ui/`, `autoload/` ni `es.json`).
- **Aprobación del usuario (global):** el piloto de 3 retratos de Francia se mostró y el usuario respondió, el **2026-12-29 a las 13:54 America/Mexico_City (19:55:13Z)**: *«Apruebo los 3 retratos. Adelante, puedes generar los 137 retratos restantes.»*. Alcance: los 3 del piloto + los 137 restantes. No hubo aprobación de cableado UI. Cita literal y registro en `C:\Proyectos\gk2f_r4_evidence\art_court\state.json` (`approval`) y en el campo `approval_note` de los 140 assets.
- **Modelo:** `openrouter/openai/gpt-image-2.5-flare` (obligatorio; plugin OMG `openrouter 0.1.3`), vía **MCP `ohmygame`** (`gen_image`), 1K (1024×1024), ratio 1:1, con **imagen de referencia obligatoria** = retrato TSB del soberano de la facción (256×256, `content/tsb/art/portraits/<retrato>.png`), una por llamada. Sin generación directa fuera de OMG; la clave OpenRouter no se imprime ni se versiona.
- **Post-proceso:** reducción 1024→256 con **Lanczos** (Pillow 11.3.0, RGB, PNG). Los 1K originales quedan fuera del repo (`C:\Proyectos\gk2f_r4_evidence\art_court\src_1k\` y `.ohmygame/media/plugins/openrouter/`). El plugin OMG 0.1.3 no expone `quality`; se probó `options:{"quality":"low"}` y se ignora (el cuerpo enviado solo lleva model/prompt/resolution/aspect_ratio/input_references).
- **Prompt congelado (idéntico en estructura en los 140):** `Original bust portrait, <rol/edad/cultura/vestuario con color de facción>. Same style as attached royal portrait: sober medieval oil portrait, muted colors, dark plain background, head and shoulders, square. Fictional character.` La cadena de estilo (`Same style ... square.`) y la coletilla `Fictional character.` son idénticas en todos. Prompts completos en `C:\Proyectos\gk2f_r4_evidence\art_court\prompts_all.json`, `previews/<lote>/prompts.json` y en `manifest.json` (`prompt` de cada asset).
- **Culturas (según el encargo):** occidental (france, england, scotland, hre, bohemia, hungary, poland, papacy), ibérica (castile, aragon, granada), balcánica (byzantium), esteparia (golden_horde), mameluca (mamluks). Nota: `factions.json` clasifica hungary como `balcanica` y papacy como `italiana`; para el vestuario se siguió la agrupación explícita del encargo (occidental para ambos).
- **Originalidad:** personajes ficticios, sin parecido pretendido con personas reales; sin referencias a Koei/GK2/franquicias/artistas vivos/obras protegidas; los prompts no contienen esos términos (verificado). No se regeneran los 14 retratos de soberanos (TSB); no se tocan sprites, tiles ni iconos.

## 2. Lotes y coste real medido

OMG 0.1.3 **no expone** `usage.cost` por trabajo. El coste real se midió en **solo lectura** con la API de créditos de OpenRouter (`GET /api/v1/credits`, `total_usage`), esperando a que la contabilidad se estabilizara tras cada lote; nunca se imprimió la clave. Para el piloto (generado antes de instrumentar el `credits before`) se atribuyó el coste unitario real medido en la llamada individual de calibración (`france_general_joven`: $0.022861). `usage.cost` por asset = coste del lote / nº de imágenes (en `france_general_joven`, el valor exacto de su llamada individual).

| Lote | Contenido | Nº | Coste real medido (USD) | $/imagen | Previews / notas |
|---|---|---|---|---|---|
| pilot | france (3: `general_veteran`, `dama`, `heredera`) | 3 | 0.068583000 | 0.022861 | `previews/pilot/` |
| france | france | 7 | 0.115564702 | 0.016509 | `previews/france/` (6 del lote + `general_joven`, generado en la calibración y facturado aparte: $0.022861) |
| england | england | 10 | 0.145144594 | 0.014514 | `previews/england/` |
| hre | hre | 10 | 0.137698588 | 0.013770 | `previews/hre/` |
| bohemia | bohemia | 10 | 0.119478112 | 0.011948 | `previews/bohemia/` |
| hungary | hungary | 10 | 0.112192030 | 0.011219 | `previews/hungary/` |
| castile | castile | 10 | 0.151399330 | 0.015140 | `previews/castile/` |
| aragon | aragon | 10 | 0.134084160 | 0.013408 | `previews/aragon/` |
| poland | poland | 10 | 0.119512792 | 0.011951 | `previews/poland/` |
| scotland | scotland | 10 | 0.133916284 | 0.013392 | `previews/scotland/` |
| papacy | papacy | 10 | 0.130601898 | 0.013060 | `previews/papacy/` |
| granada | granada | 10 | 0.112075780 | 0.011208 | `previews/granada/` |
| mamluks | mamluks | 10 | 0.044672882 | 0.004467 | `previews/mamluks/` |
| golden_horde | golden_horde | 10 | 0.119414956 | 0.011941 | `previews/golden_horde/` |
| byzantium | byzantium | 10 | 0.119583368 | 0.011958 | `previews/byzantium/` |
| **Total** | **14 facciones** | **140** | **1.763922** | **0.012599** | 15 lotes + 1 llamada individual de calibración |

- **Atribución por lotes en el manifiesto:** 1.763922 USD. Cada asset lleva `usage{cost, currency:"USD", method, note}`.
- **Coste real del encargo (clave OpenRouter que usa OMG, `GET /api/v1/key` `usage`):** 0.740653 (primera lectura, 19:13:02Z) → **2.418106** (20:59:08Z) = **+$1.677453**. Cubre los 140 retratos finales, la variante v2 descartada y la llamada de calibración; si el primer piloto no estaba ya contabilizado en la lectura inicial, el total es ≈ **$1.68–1.70**. Media real ≈ **$0.012/imagen** (140 imágenes por ~$1.68).
- **Conciliación:** el delta de `total_usage` de la cuenta fue 4.250301519 → 6.381801846 = +$2.131500, pero incluye ≈$0.454 de actividad ajena a esta clave/ventana; no se usa como coste del encargo. La suma de atribuciones por lote ($1.763922) supera en ~5% al gasto de la clave por ruido de la contabilidad agregada (deltas tomados en momentos de estabilización). **Coste real reportado: ≈$1.68–1.70**, DENTRO del presupuesto esperado del encargo ($0.85–2.00). La proyección inicial de ≈$3.2 (hecha con el coste unitario de la primera llamada, $0.0229) resultó pesimista: el coste medio por imagen de los lotes fue $0.011–0.015.
- **Incidencias:** 1 fallo transitorio de red en `papacy_dama` (`ECONNRESET`), reintentado con éxito y contabilizado una sola vez (10 imágenes en el lote). 4 imágenes de Polonia y 3 de Escocia volvieron con fondo transparente y se aplanaron a RGB (fondo oscuro) con `.convert("RGB")` antes del Lanczos; revisadas en sus hojas de contactos (Polonia) y coherentes con el resto. En HRE/Aragón/Mamlucs se corrigió la gramática `a imperial/ochre/olive` → `an ...` en `prompts_all.json` (el matcher de trabajos tolera `a/an`; el prompt del manifiesto es el corregido).
- **Variante descartada:** `france_general_veteran` v2 (segunda generación del piloto; no se usa en el manifiesto; `src_1k/france_general_veteran_v2_1k.png`). `france_general_joven` se generó en la calibración y quedó como asset válido del lote de Francia.

## 3. Manifiesto y schema

- `content/tsb/art/manifest.json` → `assets`: **154** = 14 assets OMG de R2 (intactos, comparados contra `HEAD`) + **140 `court_portrait`**, todos `approved:true`, con `batch` (pilot / france / … / byzantium), `faction`, `role`, `faction_color`, `culture`, `reference` (retrato del soberano), `usage`, `approval_note` y prompts. SHA/dimensiones verificados.
- `content/tsb/schema/art_manifest.schema.json` ampliado: `assets` 14→**154 máximo**, `kind` añade `court_portrait`, `path` admite `portraits/court/[a-z_]+\.png`, `approved` pasa a booleano, `batch.enum` añade `pilot` y los 14 ids de facción, y se añaden propiedades opcionales `faction/role/faction_color/culture/reference/usage` (`usage.cost` numérico obligatorio).
- La validación del manifiesto contra el schema queda cubierta por R2/R3/R4 (en verde).
- Godot: import ejecutado → **140 `.import`** nuevos en `content/tsb/art/portraits/court/` (versionados, como el resto de retratos); 0 `.import` en `docs/qa/evidence` (`.gdignore`).

## 4. Harnesses (regresión) — adaptación mínima

Los retratos de corte viven en `manifest.assets`, así que las comprobaciones que exigían «14 assets» se ajustaron al mínimo para contar los 14 assets de R2 por `kind != "court_portrait"` (sin tocar ninguna otra aserción):
- `tests/run_r2_tests.gd`: `r2_assets` = 14; validaciones de archivo/SHA/dimensiones/prompt/modelo se aplican a todos los assets OMG; `kind_counts`/`batch_counts`/`all_approved` siguen siendo de R2 (14).
- `tests/run_r3_tests.gd`: cuenta 14 assets no-`court_portrait` en `manifest.assets`.
- `tests/run_r4_tests.gd`: ídem.

**Resultado final con 154 assets en el manifiesto (2026-12-29):** **R1 194/0 · R2 308/0 · R3 412/0 · R4 553/0** — todos `HARNESS_OK`. Logs en `docs/qa/evidence/art_court/harnesses/r1.log … r4.log` y copia de trabajo en `C:\Proyectos\gk2f_r4_evidence\art_court\harnesses\`.

## 5. Verificación de assets

`docs/qa/evidence/art_court/verification_court.json` (script `C:\Proyectos\gk2f_r4_evidence\art_court\art_court_verify.py`): **140 assets de corte, 14 de R2, 0 errores**. Comprueba: 14×10 ids exactos, PNG 256×256, SHA-256 recalculado, `approved:true`, `model`/`author`/`originality`, prompt con cadena de estilo congelada, ausencia de términos prohibidos (koei, genghis, gk2, khan, firaxis, sid meier), `reference` existente, `usage.cost`, `batch` correcto, 140 PNG en el directorio y 14 assets R2 idénticos a `HEAD`. `counts = 154`.

## 6. TSB — integridad antes/después

- Baseline R2: `C:\Proyectos\gk2f_r2_evidence\tsb_before_files.csv` (6053 archivos, 2 571 107 754 bytes).
- **Después:** `PS: files=6053 added=0 removed=0 changed=0` (comparación de `Length` y `LastWriteTimeUtc` en PowerShell, igual que en el cierre de R4; el CSV baseline guarda la fecha en formato local es-MX). Root `.git` en TSB: **no**; repo anidado preexistente `sovereigns-blood/.git`: **sí**, no modificado. No se escribió nada dentro de TSB. Detalle en `docs/qa/evidence/art_court/c10_tsb_integrity_court.txt`. No se capturaron hashes de contenido en el baseline, por lo que no se afirma comparación byte a byte.

## 7. Aprobaciones del usuario

- **Piloto (3 Francia):** aprobado explícitamente el **2026-12-29 13:54 America/Mexico_City (19:55:13Z)**. Texto literal: *«Apruebo los 3 retratos. Adelante, puedes generar los 137 retratos restantes.»*. Alcance global: piloto + 137 restantes.
- **Lotes por facción (137):** generados al amparo de la misma aprobación («Adelante, puedes generar los 137 retratos restantes»); los 140 assets quedan `approved:true` con `approval_note` citando la frase.
- **Cableado UI:** **no aprobado** — no se tocó `ui/`, `autoload/` ni `es.json`. Los retratos existen como assets + manifiesto; su uso en pantalla queda para una aprobación posterior.

## 8. Previews

- Por lote: `previews/pilot/` (3), `previews/france/` (7), `previews/england/` … `previews/byzantium/` (10 cada una) = **140 PNG 256×256**, cada carpeta con `_contact_sheet.png` y `prompts.json`.
- Global: `previews/all/_contact_sheet.png` (14 facciones × 10 roles, 1430×2558; `previews/all/layout.json` con el orden) y `previews/all/` (hoja global; ver `layout.json`).

## 9. Retratos generados (140, 256×256, SHA-256)

Ruta base `content/tsb/art/portraits/court/` (las rutas de la tabla son relativas a `content/tsb/art/`). Todos los SHA-256 están recalculados y coinciden con `manifest.json`.

### france

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `france_general_veteran` | `portraits/court/france_general_veteran.png` | `11b0d7de64ae1f7674d19ed7825f1f295f0c1fb266cfddd956e6cfb20304b7f1` |
| general_joven | `france_general_joven` | `portraits/court/france_general_joven.png` | `6abec01116e864976fd87cfb1c4ca5dcb09fb75aae626e7052c5f244d91cee73` |
| capitan | `france_capitan` | `portraits/court/france_capitan.png` | `caa97651fd2ac4b6555ebab9267e3f958d3bbbcddc97d4f035e64bdc9190c49a` |
| consejero | `france_consejero` | `portraits/court/france_consejero.png` | `3341210c791f2081fe470fac6794681572eeda339744d26eea5287e0d71ad2f7` |
| noble_hombre | `france_noble_hombre` | `portraits/court/france_noble_hombre.png` | `69bd78ab02428c11b55cb4f4a6a58a1ecbcf2793709f066e8bf460377fa7eb5d` |
| dama | `france_dama` | `portraits/court/france_dama.png` | `2acfc74628873c60f1686c4108af28f50ee850053f5b83d6c64e643625e62e88` |
| cortesana_joven | `france_cortesana_joven` | `portraits/court/france_cortesana_joven.png` | `c58f3ce9d6d962f2169f34ff76cec9fc661d2f80f1e3cda6b2fc8f0852616a95` |
| heredero | `france_heredero` | `portraits/court/france_heredero.png` | `154377e1a38dee3f3ea5e88e2b38704c99f0301abde57f53080fbfff5b8bfad5` |
| heredera | `france_heredera` | `portraits/court/france_heredera.png` | `61f6bf3cfccc1140c57b09e06c081bdc1290c34068f92ff006892c04fdeb28fe` |
| nino | `france_nino` | `portraits/court/france_nino.png` | `0e466aee313ba12ab96fb1cce0bb82b554862e0ef46b8d74d79cbfa70b81df73` |

### england

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `england_general_veteran` | `portraits/court/england_general_veteran.png` | `96ee977552c436cb9d2054678988cd99f11e061650f47f23a8af41b028e8c25d` |
| general_joven | `england_general_joven` | `portraits/court/england_general_joven.png` | `342e341427661e24673d0adf1ded1089bf3d5e2543a0be33037b928b76a9516b` |
| capitan | `england_capitan` | `portraits/court/england_capitan.png` | `a87feb8331fbeb367da054a80ccba9b836600d79f1bacaeab7f4f53180ace2a3` |
| consejero | `england_consejero` | `portraits/court/england_consejero.png` | `4fc098dd28e219f4dbaf67889b1bd8201e5536d2bc5cc9908f86ea2611721379` |
| noble_hombre | `england_noble_hombre` | `portraits/court/england_noble_hombre.png` | `c069c30901423d2af355d6c13bff38b342d9386ede1cbd27203c609cc7f24bf5` |
| dama | `england_dama` | `portraits/court/england_dama.png` | `fbb7d95f9fd1756a65c9c3d4ddd2912d87b24a0e2842def513dcbfacb016a517` |
| cortesana_joven | `england_cortesana_joven` | `portraits/court/england_cortesana_joven.png` | `7f1023657a39e3c404c1d347cdfffb99950714c85f6aa65a2fec5efccf775817` |
| heredero | `england_heredero` | `portraits/court/england_heredero.png` | `60763314f92cdb8c8c7aa0701be37329050196057a8a5ff556dbae08fbe4ff10` |
| heredera | `england_heredera` | `portraits/court/england_heredera.png` | `4fc6f452eb6f1d14f8a3f36295c26c108afc6957b188b6ccb3b26420f42bf090` |
| nino | `england_nino` | `portraits/court/england_nino.png` | `8db8eacfc198736a51faeef9501c062c250202d56c75da7854ac6c6e51a958ee` |

### hre

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `hre_general_veteran` | `portraits/court/hre_general_veteran.png` | `858461572aafc3b06b9d4492aab8a9100f28285fcde5928494f175a4f4c15e12` |
| general_joven | `hre_general_joven` | `portraits/court/hre_general_joven.png` | `9809d4e0a6814dc37876c873d5b7b10440758143d198742a980860c887834f34` |
| capitan | `hre_capitan` | `portraits/court/hre_capitan.png` | `6122f8af3774f45fa3b962a0faa77f093b9aee3b05dd77c1e2f2c94d256e71f9` |
| consejero | `hre_consejero` | `portraits/court/hre_consejero.png` | `ed2fcdaea171d8e2eb811405caaada4a7c2e9dc81c9d4d530db108fdc50f89d7` |
| noble_hombre | `hre_noble_hombre` | `portraits/court/hre_noble_hombre.png` | `336dbd84ee1d26b7c51082b995389d2c97513318b914b717a9512984a2a811de` |
| dama | `hre_dama` | `portraits/court/hre_dama.png` | `c6ae8a44d4960ea2b73589b90d7b51e7ff0f6e562605be84fb58493b39de8e04` |
| cortesana_joven | `hre_cortesana_joven` | `portraits/court/hre_cortesana_joven.png` | `5e3ad55e562cce9c3caf33a14f267536510d4d2281085e87158af4c79b51688b` |
| heredero | `hre_heredero` | `portraits/court/hre_heredero.png` | `f6e753687d7f39e3e054f507d505c7f180871b7a93d8a858281b0944fab7db1d` |
| heredera | `hre_heredera` | `portraits/court/hre_heredera.png` | `f3cd2cd611dc776334d87a06df98acd6e408f02dcf5ab2fc448de842bb160e19` |
| nino | `hre_nino` | `portraits/court/hre_nino.png` | `4bc8640f58dedb6e1b72ed9e2a1928e5e5021f82b311d4e10dbc61f588f17124` |

### bohemia

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `bohemia_general_veteran` | `portraits/court/bohemia_general_veteran.png` | `92432ba6314ef61ec6f1f9b60346add47a4492501bcbb1c624445ac040b0ac5b` |
| general_joven | `bohemia_general_joven` | `portraits/court/bohemia_general_joven.png` | `76d0946eef5fc6ac86f9c41f66eb81d7f692d3aba8e6a634d13535d7a7ee439d` |
| capitan | `bohemia_capitan` | `portraits/court/bohemia_capitan.png` | `7b96f7f344a5e99106e9afa8526d015988708a16c0591a4dc990d45c5b8ac4c3` |
| consejero | `bohemia_consejero` | `portraits/court/bohemia_consejero.png` | `a89a31db335c89ff45803700ab29f0184f3b601296c53b6e28f6c060d572d9dc` |
| noble_hombre | `bohemia_noble_hombre` | `portraits/court/bohemia_noble_hombre.png` | `5edbffa9f33a9009700add6d5d2e9ba3ef44e6d09be62309e583aeb34ec0d952` |
| dama | `bohemia_dama` | `portraits/court/bohemia_dama.png` | `9e50f01edccd1d3172179bd1a10bf42d621283d701dad2f759c0efd4413bb76b` |
| cortesana_joven | `bohemia_cortesana_joven` | `portraits/court/bohemia_cortesana_joven.png` | `221dfdf1b1e7201f4e14ffd60ad1149b90ed33483904452f0961685384970496` |
| heredero | `bohemia_heredero` | `portraits/court/bohemia_heredero.png` | `198062274f93ee919b5e882cc56f959b9a032874bed7a6ce52519200d9a47748` |
| heredera | `bohemia_heredera` | `portraits/court/bohemia_heredera.png` | `a797d77014806819e7b0bb200fd2534a1809b56a3554f0cd3e3e7ab9669ec02d` |
| nino | `bohemia_nino` | `portraits/court/bohemia_nino.png` | `49d00d70bb098cb24528bae14d06916b75eac58eb7c0720d4a17f976246e0b90` |

### hungary

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `hungary_general_veteran` | `portraits/court/hungary_general_veteran.png` | `8cdd01ef6151867d554e699c71fbb3bc9f746a6a6821e596c8356b65f595e252` |
| general_joven | `hungary_general_joven` | `portraits/court/hungary_general_joven.png` | `a021e3b2045b2a8441bd6fd3e1110db498a240fbb3ef2386231cabf51edc65e0` |
| capitan | `hungary_capitan` | `portraits/court/hungary_capitan.png` | `2635897d432645865caf06d4c1eca08dc4912c14646e12745f90b3450c29b887` |
| consejero | `hungary_consejero` | `portraits/court/hungary_consejero.png` | `d50fa16f96e3d4f43fdbbfc981b43dd07fb8cd71a26c019ad1cce6b1bcdd2876` |
| noble_hombre | `hungary_noble_hombre` | `portraits/court/hungary_noble_hombre.png` | `28261ca14e0c252c4d2ee499a7affc0517ea63184742f6b6c90cd92da99f2717` |
| dama | `hungary_dama` | `portraits/court/hungary_dama.png` | `dba3e75a4828928a31d71ae0c441b6569bd3d315e3205bd7c509bc0c448bd852` |
| cortesana_joven | `hungary_cortesana_joven` | `portraits/court/hungary_cortesana_joven.png` | `28b7a81bc734bf02e561d38d5d1d0d1b6369e835b6f1ba2e36bc36cc1eccd9fe` |
| heredero | `hungary_heredero` | `portraits/court/hungary_heredero.png` | `1bc3febefeb5c20bff9ad584bb474b7cf92d4c04ecf871d147205405ff6c5882` |
| heredera | `hungary_heredera` | `portraits/court/hungary_heredera.png` | `3f63619c835fc9932638d19f94ffc3a4ba26f9227c76aa1b550b80e0cb3f6c8c` |
| nino | `hungary_nino` | `portraits/court/hungary_nino.png` | `67e543f6d6584429210552cbfa7246ecb7938c009cbe95ef147fbc5a4f5abf79` |

### castile

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `castile_general_veteran` | `portraits/court/castile_general_veteran.png` | `364df07504de7ed1af67e762e81212883266e8cd20a15190856656086a77140a` |
| general_joven | `castile_general_joven` | `portraits/court/castile_general_joven.png` | `05fc7be9806db887ba79eaeffbd06d1bf88a5975d25b0dd364eddfe64fd51bbd` |
| capitan | `castile_capitan` | `portraits/court/castile_capitan.png` | `e44096db13993f3aa5ea499ebcd8bede30d6e50c6aa6fc03ed67259b231d2c17` |
| consejero | `castile_consejero` | `portraits/court/castile_consejero.png` | `f39406ff40afb2a7a8a2397aa76ea2e37fcecd53b8e6e41dacc7da78eb8ef6ad` |
| noble_hombre | `castile_noble_hombre` | `portraits/court/castile_noble_hombre.png` | `ce7a48abeeb1354b0c2c2b04cb841812887e7534bc4795064dd12108f02f5294` |
| dama | `castile_dama` | `portraits/court/castile_dama.png` | `41c178deb34d571995cf0b303a12cbe786bc977a4ebc144dafb6d355d7bcf318` |
| cortesana_joven | `castile_cortesana_joven` | `portraits/court/castile_cortesana_joven.png` | `6cff4a477e96cca8c52a2ffc836a4f7646a10e53faacf35d5a6a9f6eaa3594c1` |
| heredero | `castile_heredero` | `portraits/court/castile_heredero.png` | `0846e6826c7f38aed6c1e6a9d6aca8b2c4a073212c10a7ebfe216717233294ae` |
| heredera | `castile_heredera` | `portraits/court/castile_heredera.png` | `0e4a3487981330742df1324fdf3481d360abcd38a37d26fcc4dc7259784afc15` |
| nino | `castile_nino` | `portraits/court/castile_nino.png` | `075bc7132f609282d63fa1f13d7312e85bec92d35b5a58411c77bd4018e777d2` |

### aragon

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `aragon_general_veteran` | `portraits/court/aragon_general_veteran.png` | `6831b85b34d0550a54963ee84608e09f4414a1f6f3727acc3130c3e136558e12` |
| general_joven | `aragon_general_joven` | `portraits/court/aragon_general_joven.png` | `e0eb5600f549fa0a9e0b24ae25c4c0c64bee588c03286475e2949007dfbe437f` |
| capitan | `aragon_capitan` | `portraits/court/aragon_capitan.png` | `c8793fe9b4b59471a7600639ad5074bde7bf9d4372fe3433820c16b1f82c93d6` |
| consejero | `aragon_consejero` | `portraits/court/aragon_consejero.png` | `54cc866772a1039269be46d80d1be6caf06a7dfd4d2cd0a1f5a627aeedbf731b` |
| noble_hombre | `aragon_noble_hombre` | `portraits/court/aragon_noble_hombre.png` | `0cd7514fe7401990be0d03350156deb94fa7b3d518c38e3ecc9f63d15c14a329` |
| dama | `aragon_dama` | `portraits/court/aragon_dama.png` | `62cfb9055edd89e999f404c5f880c19f8830fba65042faa1b3a8106be9dd7c7b` |
| cortesana_joven | `aragon_cortesana_joven` | `portraits/court/aragon_cortesana_joven.png` | `549e359943d1864e8c14005c3da075eb68e96a0a74a7e253d73c386579538640` |
| heredero | `aragon_heredero` | `portraits/court/aragon_heredero.png` | `0b489a742afdeac7a9609882d0baf33221f4bded31b0955766a5be0e348f81d0` |
| heredera | `aragon_heredera` | `portraits/court/aragon_heredera.png` | `c1b420a99848cbdc087944c961adfc7ef55f12c6c89152a62bfbf3d9bb6f8530` |
| nino | `aragon_nino` | `portraits/court/aragon_nino.png` | `f6975a6e4091eb458998012a99d88a5a3e8993a5eb496539a1d88e171b9e696c` |

### poland

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `poland_general_veteran` | `portraits/court/poland_general_veteran.png` | `5564cfb236a5588e8a6e0e93aef1740690e36db58e6a22f5a01db7a3ca817d49` |
| general_joven | `poland_general_joven` | `portraits/court/poland_general_joven.png` | `ec3eff424d71059c60efd57c13868280423815caf7c0af1585b53d26d3d460e0` |
| capitan | `poland_capitan` | `portraits/court/poland_capitan.png` | `b7cae88976aff59ea4fa3b55c8c2e935ae97104343bdf991b305fc162500277b` |
| consejero | `poland_consejero` | `portraits/court/poland_consejero.png` | `33645f601f4b224e3b4a5228d9f26b6409424d7a1e221a7a8ff968cd1d072119` |
| noble_hombre | `poland_noble_hombre` | `portraits/court/poland_noble_hombre.png` | `bb411b7838154dd44bca70243196dcc15e0791174becce4058cdad863c47f9a7` |
| dama | `poland_dama` | `portraits/court/poland_dama.png` | `8c02777c24dc0d0bf5c150dc8f920155dda5e4654d7cf4c736a99fd95ea7df2e` |
| cortesana_joven | `poland_cortesana_joven` | `portraits/court/poland_cortesana_joven.png` | `fcf4c4d59270924dff8e08c13c0edf3dd3c1e1b4bb0fa8101feef843c2b31947` |
| heredero | `poland_heredero` | `portraits/court/poland_heredero.png` | `8342782f1a4d1b19f10e7bd23ab051aa7ab650a3d571b422d03030ff47d925c0` |
| heredera | `poland_heredera` | `portraits/court/poland_heredera.png` | `8a7e14deb22583cb015d92b18a8ae201f44ec8de97ddc860372d7559970d9535` |
| nino | `poland_nino` | `portraits/court/poland_nino.png` | `3f6d9ac00778bb716d8a1beed0839fe2bdf40c96724443611ead244b8fcbf3b2` |

### scotland

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `scotland_general_veteran` | `portraits/court/scotland_general_veteran.png` | `215cc59c9528d5e268ebdc62d1f5f75be44bb1351e3bfb4edb6d2d842eb7b6d0` |
| general_joven | `scotland_general_joven` | `portraits/court/scotland_general_joven.png` | `b49bb16b64281da4b87b9b87c1c2dc35b4456bf35ec53fa5c0b4737f518da52e` |
| capitan | `scotland_capitan` | `portraits/court/scotland_capitan.png` | `a6a6062311dad108e2c35cf2fdc8d9545cc14104e05289dc452d808f16f651c9` |
| consejero | `scotland_consejero` | `portraits/court/scotland_consejero.png` | `b7d8e464343f2a64531674b8d386c1c05468c465c6e1297eef1d37c96c4ee60e` |
| noble_hombre | `scotland_noble_hombre` | `portraits/court/scotland_noble_hombre.png` | `7ba1563f436a53ba6cae5b12ff788c0b116ea58046b2132b59ced2c4c5de6410` |
| dama | `scotland_dama` | `portraits/court/scotland_dama.png` | `6e5231486714288cf01aeff89665878f54dfac0d81c2d94fd8bb49868d376b7c` |
| cortesana_joven | `scotland_cortesana_joven` | `portraits/court/scotland_cortesana_joven.png` | `277dcb45b038386c1eb466e97c58eaa1c3008673b5c9609538802df9505838e8` |
| heredero | `scotland_heredero` | `portraits/court/scotland_heredero.png` | `00951162f47c909477b078c93a0752fffb2719d69e4dd82c156c7e679c8b6b5e` |
| heredera | `scotland_heredera` | `portraits/court/scotland_heredera.png` | `1ad34ece5d56e4ec437eab6b7d5955321d936c4f3dee6f090cfa6bc88c8bf982` |
| nino | `scotland_nino` | `portraits/court/scotland_nino.png` | `8a8fefadcc9794b38aa55b1f17eef9b934c5c3ab2bafdaedf9b878c98386ce9e` |

### papacy

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `papacy_general_veteran` | `portraits/court/papacy_general_veteran.png` | `e56b1b24c262eb85f6e660d386c289c3c43d0e9a4bc0c2294d29cca3c5077133` |
| general_joven | `papacy_general_joven` | `portraits/court/papacy_general_joven.png` | `04b1678d1a0f0c7d937b0d25892e08ca17304cc00ac76f20bf9f6002be2a1556` |
| capitan | `papacy_capitan` | `portraits/court/papacy_capitan.png` | `7d31c6c1e4bdc29bc50f4982b648ecace7a71cb77d72de55d133dd926352e955` |
| consejero | `papacy_consejero` | `portraits/court/papacy_consejero.png` | `ea31a3ce340a1dc5e5a8109fffca7edbed0a581703c1a0320bacff546e9edde6` |
| noble_hombre | `papacy_noble_hombre` | `portraits/court/papacy_noble_hombre.png` | `e8f5469f7d5b893920175ea8a9fc70dc25cfb420e2698d6647c4f337ddfd3d3b` |
| dama | `papacy_dama` | `portraits/court/papacy_dama.png` | `bc2707f1d9884292731a0af97c10582fa8bd985a2e872e1316d514f695d32797` |
| cortesana_joven | `papacy_cortesana_joven` | `portraits/court/papacy_cortesana_joven.png` | `6409c3ace408afd1693e8ad2c7019a14ee65eb19ac5cc8f93ca06bc85ae71f1a` |
| heredero | `papacy_heredero` | `portraits/court/papacy_heredero.png` | `d4ffbc79a0c5ddfcca5a9ccc97126ab94381e7a4acd12887acc54219fef7d01b` |
| heredera | `papacy_heredera` | `portraits/court/papacy_heredera.png` | `12d1d87f329c44d05c6abd13210163cc65bb9f8878c78b5082f808ba9576cce7` |
| nino | `papacy_nino` | `portraits/court/papacy_nino.png` | `51af217cba4982471351b92f68c7bc1889b174fb35df909d8ca968877d8228a9` |

### granada

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `granada_general_veteran` | `portraits/court/granada_general_veteran.png` | `0a5adf807e36cc2fb0df70d9cc9437d19a5ba9eb8309ef9d7be59d6c7dd1e00e` |
| general_joven | `granada_general_joven` | `portraits/court/granada_general_joven.png` | `13afaaf8c7bcb1b12b6317a5dec6ddaf0abd3b443def7ec37650f09d29e53e8a` |
| capitan | `granada_capitan` | `portraits/court/granada_capitan.png` | `7ab46369ed5daa7034d0962055a0771fac44ab44a16b40fc32f8dc34b3956e76` |
| consejero | `granada_consejero` | `portraits/court/granada_consejero.png` | `943b2255cee07118d675e571e4a9b3777e45608f608c8404b61de9735edd5739` |
| noble_hombre | `granada_noble_hombre` | `portraits/court/granada_noble_hombre.png` | `60f5034ed95e065bff4eb94729870417e180ea3b00e15623e0c0c01e4c675c47` |
| dama | `granada_dama` | `portraits/court/granada_dama.png` | `15a71ba8887e6cb7f6086516816e7f63fc3fb6e2dec35c58e0f9730acfd6b069` |
| cortesana_joven | `granada_cortesana_joven` | `portraits/court/granada_cortesana_joven.png` | `4e8c380f5f61bd64abc6bbaf6662ed326e1301ad7c4ca94a308e4439f452a1bb` |
| heredero | `granada_heredero` | `portraits/court/granada_heredero.png` | `528ea8616dbdb4320cda76a5940350722a53b6fc7fa05325191345289775ff14` |
| heredera | `granada_heredera` | `portraits/court/granada_heredera.png` | `e7946c3fb9e9667487210a83da48a34a5203ac8614a058c5b5b74db92f23e500` |
| nino | `granada_nino` | `portraits/court/granada_nino.png` | `25535527b4095f7dc874ea09b852153e292a3d6a9be6d7e2bf85a3b08ba01102` |

### mamluks

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `mamluks_general_veteran` | `portraits/court/mamluks_general_veteran.png` | `399dc6026407e4d0c0ac0a949ada3287d4601f71da026fdd24d0ebeb38518dd7` |
| general_joven | `mamluks_general_joven` | `portraits/court/mamluks_general_joven.png` | `6d013fc4d374b0fe33473868e4a48ebdfd5a49e27439915fc7296ee6f7bf2796` |
| capitan | `mamluks_capitan` | `portraits/court/mamluks_capitan.png` | `dc2895d578a5258b03a9ae99dcc3107e133a5d86caa8cb93becc54dd8b94dfcc` |
| consejero | `mamluks_consejero` | `portraits/court/mamluks_consejero.png` | `bf5228cc3ecc5f5f9a84ce4525598b6497f02e2ac3fb3ebb992d17a433f9196a` |
| noble_hombre | `mamluks_noble_hombre` | `portraits/court/mamluks_noble_hombre.png` | `1d523d19e1ed6626cfaa634341d3ac38a274f8395de01a7c48c1986139cc2a64` |
| dama | `mamluks_dama` | `portraits/court/mamluks_dama.png` | `7b8693a3732e74ffc15c750a8e779659b128fb250862e1f6fbc36cdb3edd257d` |
| cortesana_joven | `mamluks_cortesana_joven` | `portraits/court/mamluks_cortesana_joven.png` | `a9275b32f1425ee9434d18f0f4e2843b1852cbf1fb3f24e9a57c88c9f9c30233` |
| heredero | `mamluks_heredero` | `portraits/court/mamluks_heredero.png` | `cc370e1f89c6d22cc80b10351c5a366bed89dd54bef7e659bb7f257f1b68efed` |
| heredera | `mamluks_heredera` | `portraits/court/mamluks_heredera.png` | `a059de5b590af9845f999be0bc939ad25ea4e713bacefeb9c5af4d541282b6c4` |
| nino | `mamluks_nino` | `portraits/court/mamluks_nino.png` | `0d715c35e9500adc40d207102bd06d2e46340b2536dd337ae81cc27e3924bd5a` |

### golden_horde

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `golden_horde_general_veteran` | `portraits/court/golden_horde_general_veteran.png` | `8d6a3b4067007baf1c34b0d3dc8b9bb9b520c0762cca704697544297381c3296` |
| general_joven | `golden_horde_general_joven` | `portraits/court/golden_horde_general_joven.png` | `96b66724f2442ca1ac46f30e74d7120289cedb60fc7bda0f37be615d700766fe` |
| capitan | `golden_horde_capitan` | `portraits/court/golden_horde_capitan.png` | `3cb262747e21271f0d988b4a603b1e06a2b7fab9b2fcc56cc36b85331642f967` |
| consejero | `golden_horde_consejero` | `portraits/court/golden_horde_consejero.png` | `b2a5d3929d1fa181b9069aecc5783cbe8dec22350e7c4ba3dd79f1b4851db131` |
| noble_hombre | `golden_horde_noble_hombre` | `portraits/court/golden_horde_noble_hombre.png` | `9d2f60ca5a6774f91764c7c987ce51e79938f20a38246ac69425d9be8c77a3ba` |
| dama | `golden_horde_dama` | `portraits/court/golden_horde_dama.png` | `d1d4bf52b5385c4b0401226c56d6b428b816180d5381fe3e447044aead37c540` |
| cortesana_joven | `golden_horde_cortesana_joven` | `portraits/court/golden_horde_cortesana_joven.png` | `12665fa90dd09d5ee64a82ba20c791cd4fb633422693ac572ea49cd75723c0ee` |
| heredero | `golden_horde_heredero` | `portraits/court/golden_horde_heredero.png` | `72241fc16fb58ffe2056b211d5629d5e997a9f159bbd7096bc0f16fba974ab94` |
| heredera | `golden_horde_heredera` | `portraits/court/golden_horde_heredera.png` | `2eb27a3e79dbfdcfa1da7ac0e5d34b9b40fc3b8ba6a010ec0b9ea6d4b49a7196` |
| nino | `golden_horde_nino` | `portraits/court/golden_horde_nino.png` | `87e551c90170d6378cb88d8d8768cb11af04698e858c425c011040e7190ed4b4` |

### byzantium

| Rol | id | path | SHA-256 |
|---|---|---|---|
| general_veteran | `byzantium_general_veteran` | `portraits/court/byzantium_general_veteran.png` | `c852280fc0e10555e20993a24640695b90377a8da74a228e9556678dfd5507c1` |
| general_joven | `byzantium_general_joven` | `portraits/court/byzantium_general_joven.png` | `50a725aa0b50311a60ffd430e1f2f542a61b743d15232cf74393a99dd38736fb` |
| capitan | `byzantium_capitan` | `portraits/court/byzantium_capitan.png` | `907db875622b2eb43ba883e685c918aa6bb8cfeb2f3f0c98dc50b932fdbbee62` |
| consejero | `byzantium_consejero` | `portraits/court/byzantium_consejero.png` | `e149647550e2b8b164b90aaf084696fbc642584ed66d1f7ee55f29621652f600` |
| noble_hombre | `byzantium_noble_hombre` | `portraits/court/byzantium_noble_hombre.png` | `55addb5e7b239ad8ccb37feea85eee794b4808506f730c0cee53c3642927b37b` |
| dama | `byzantium_dama` | `portraits/court/byzantium_dama.png` | `9fdf6946ebd14d94e5243b24ecc991a9a16c7a6ff092fadca1a57b35219ad72c` |
| cortesana_joven | `byzantium_cortesana_joven` | `portraits/court/byzantium_cortesana_joven.png` | `bfec71e9e60b1cfb9d0e80d414b05f871d143400a195a82168c28ff0620a6154` |
| heredero | `byzantium_heredero` | `portraits/court/byzantium_heredero.png` | `9140c445174490e4e8bd294f992b703b09e626e823f78490bc09b6ac479e6624` |
| heredera | `byzantium_heredera` | `portraits/court/byzantium_heredera.png` | `b85383144ca63f7347235210673571b9c6a90d8f3a25c5908a35ac71917a396d` |
| nino | `byzantium_nino` | `portraits/court/byzantium_nino.png` | `797d9339442985109d6aa08f9d995e14c81aae10b63a4c32785f5a1ffd3e3390` |

## 10. Cierre

- **Commit de cierre en `main`, sin tag** (base `gk2f-r4` = `fda1c56`; siguiente tag previsto `gk2f-r5`). Incluye: 140 PNG + 140 `.import`, `manifest.json`, `art_manifest.schema.json`, adaptación mínima de `tests/run_r2/r3/r4_tests.gd`, `docs/gdd/prompt_DSH_GK2F_R4_retratos_corte_v1.md` y `docs/qa/evidence/art_court/**` (auditoría, verificación, TSB, harnesses, previews). Evidencias R1–R4 previas intactas.
- **Resumen para el usuario:** 140 retratos (3 piloto + 137), modelo `openrouter/openai/gpt-image-2.5-flare`, 256×256 Lanczos, referencia = retrato del soberano; coste real ≈ **$1.68–1.70** (clave OpenRouter; suma por lotes $1.7639) dentro del presupuesto $0.85–2; TSB 0 cambios; harnesses R1–R4 verdes (194/308/412/553 PASS, 0 FAIL); UI sin cablear; `gk2f-r4` intacto y sin tag nuevo.
