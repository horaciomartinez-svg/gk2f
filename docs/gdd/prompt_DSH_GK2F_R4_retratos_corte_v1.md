# Prompt DSH — GK2F: Retratos genéricos de corte (generales, hijos, cortesanos)

**Fecha:** 2026-12-29
**Tipo:** asignación de arte puntual (no es fase de motor). Base: tag `gk2f-r4`.
**Motivo:** los reyes tienen retrato TSB de alta calidad (14 retratos 256×256 transferidos en R3), pero generales, hijos y miembros de la corte usan el placeholder plano de iniciales. El usuario quiere un pool de retratos genéricos por reino, con diseño y vestuario coherentes con el soberano de cada facción. **Máximo 10 por reino, calidad media, bajo costo.**
**Modelo obligatorio:** **`openrouter/openai/gpt-image-2.5-flare`** (ya configurado en OMG desde R2). Configuración de costo mínimo (medido en OpenRouter, sep 2026): **resolución 1K, ratio 1:1, `quality` low o sin definir (≡ low, $0.006/imagen; `high` cuesta ×35 — prohibido)**. Prompt corto (1–2 líneas; el prompt factura por token: ~$0.006 línea corta vs ~$0.014 larga). **Presupuesto esperado: 140 imágenes ≈ $0.85–2 USD.** Alternativa si flare falla de forma persistente: `openrouter/bytedance-seed/seedream-5-0-lite` (~$0.035/imagen). Registrar el `usage.cost` real por trabajo en el manifiesto.

**Estrategia de calidad (decisión de diseño):** generar a 1024×1024 Low y **reducir a 256×256 con Lanczos** — al reducir 4×, los artefactos de baja calidad desaparecen y a 256 px una imagen Low se ve como Medium/High. La coherencia con los retratos de soberanos NO se compra con calidad sino con: (1) **imagen de referencia obligatoria** = retrato del soberano de la facción (los modelos OpenAI aceptan 16 referencias; 1 basta; coste +<7 %); (2) **cadena de estilo congelada e idéntica** en todos los prompts; (3) **unificación en la UI**: pintar los retratos de corte con el mismo marco/borde y tinte de fondo que los retratos de soberanos (la percepción de "mismo juego" viene del marco, no del píxel).

## 0. Reglas del encargo

1. **Flujo de aprobación (innegociable):** generar primero **1 lote de prueba de 3 retratos** (Francia: general veterano, dama cortesana, heredera joven) → mostrar preview al usuario → **esperar aprobación explícita** → recién entonces generar el resto por lotes de facción (1 lote = 1 facción, 10 retratos). Nada de `approved: true` sin aprobación del usuario.
2. **Registro en manifiesto:** cada retrato se añade a `content/tsb/art/manifest.json` → `assets` (kind nuevo `court_portrait`) con `id`, `path`, `width`, `height`, `sha256`, `prompt` completo, `tool`, `model`, `created_utc`, `author`, `originality` («Obra original generada para GK2F/TSB-2 con OhMyGame/OpenRouter. Sin referencias a Koei, GK2, franquicias, artistas vivos ni obras protegidas»), `approved: false` hasta la aprobación, `batch` (pilot / france / castile / …) y `approval_note`.
3. **100 % original:** sin referencias a Koei/GK2 ni obras protegidas; personajes ficticios sin parecido con personas reales.
4. **TSB intacto** (solo lectura, inventario antes/después); sin REA; solo MCP `ohmygame`; clave OpenRouter nunca commiteada; `.gitattributes` LF; escenarios 1402/1453 siguen congelados. Harnesses R1–R4 deben seguir verdes al cerrar (aunque este encargo no toca código de motor, cualquier cableado opcional debe ser null-safe).

## 1. Qué generar (10 retratos por facción, 256×256)

Pool estándar por reino (busto, estilo y vestuario coherentes con el soberano):

| # | id sugerido | Rol | Descripción |
|---|---|---|---|
| 1 | general_veteran | General | Veterano de 50–60 años, armadura con acentos del color de la facción, cicatriz o barba canosa |
| 2 | general_joven | Oficial | Oficial de 25–35 años, armadura o gambesón, capa del color de la facción |
| 3 | capitan | Capitán | Soldado de 35–45 años, media armadura, actitud severa |
| 4 | consejero | Consejero | Anciano de 60+ años, túnica sobria, gorro o capucha |
| 5 | noble_hombre | Cortesano | Noble adulto de 30–45 años, ropa rica del siglo XIV de su cultura |
| 6 | dama | Dama | Mujer noble de 30–45 años, vestido y tocado del siglo XIV de su cultura |
| 7 | cortesana_joven | Joven cortesana | Mujer joven de 18–25 años, vestido sencillo pero noble |
| 8 | heredero | Heredero | Joven de 16–20 años, ropa noble juvenil del color de la facción |
| 9 | heredera | Heredera | Joven de 16–20 años, vestido noble juvenil |
| 10 | nino | Niño de la casa | Niño de 8–12 años, ropa sencilla de buena factura |

Facciones (14): france, england, hre, bohemia, hungary, castile, aragon, poland, scotland, papacy, granada, mamluks, golden_horde, byzantium.

**Culturas para el vestuario** (desde `culture_zones.json`, misma lógica que los retratos de soberanos): occidental (france, england, scotland, hre, bohemia, hungary, poland, papacy), ibérica (castile, aragon, granada), balcánica (byzantium), esteparia (golden_horde), mameluca (mamluks). Cada retrato debe combinar: rasgos y vestuario de la cultura + acento en el **color de la facción** (de `factions.json`) + **mismo estilo pictórico que el retrato del soberano**.

## 2. Plantilla de prompt (una por retrato, en inglés)

```
Original bust portrait, [ROL: veteran general / young court lady / teenage heir], [EDAD], [CULTURA] 14th-century court, [PRENDA con acento del color de la facción]. Same style as attached royal portrait: sober medieval oil portrait, muted colors, dark plain background, head and shoulders, square. Fictional character.
```

- **Referencia obligatoria:** adjuntar como imagen de referencia el retrato del soberano de la facción (`content/tsb/art/portraits/<retrato>.png`, 256×256) para fijar estilo y vestuario.
- **Generar a 1K (1024×1024) en quality low/sin definir y reducir a 256×256 con Lanczos** (mismo procedimiento que el fondo del mercado en R2); registrar el SHA-256 del PNG final. Si OMG no expone el parámetro `quality`, verificar en el trabajo devuelto que no se haya facturado el tier alto (usage.cost ≈ $0.006, no $0.05+).
- **Prompt compacto** (1–2 líneas, sin prosa): `Original bust portrait, [ROL], [EDAD], [CULTURA] 14th-century court, [PRENDA con acento COLOR FACCIÓN]. Same style as attached royal portrait: sober medieval oil portrait, muted colors, dark plain background, head and shoulders, square.` — la cadena de estilo va congelada e idéntica en los 140 prompts.
- **Ruta destino:** `content/tsb/art/portraits/court/<faction>_<rol>.png` (p. ej. `portraits/court/france_general_veteran.png`).

## 3. Cableado opcional (solo si el usuario lo aprueba en el lote de prueba)

Sustituir el placeholder de iniciales por el pool en `family_screen.gd` / `diplomacy_screen.gd` / `governors_screen.gd`: asignar por defecto según rol (generales/capitanes → comandantes y militares; consejero/noble/damas → cortesanos; heredero/heredera/niño → hijos según género y edad; el juego puede rotar dentro del pool). **Pintar los retratos de corte con el mismo marco/borde y tinte de fondo que los retratos de soberanos** (mismo `StyleBox`/borde dorado de `map_screen.gd`/paneles de Familia) para unificar el estilo percibido. Debe ser null-safe: si falta un retrato, volver a las iniciales. Añadir textos nuevos solo en `es.json` (sección `sections.screens.family/court_portraits` si hace falta).

## 4. Evidencia y cierre

- `docs/qa/evidence/art_court/art_audit_court.md`: decisión por facción/lote, modelo usado, coste real por lote y total, aprobaciones del usuario (fecha/hora y «sí» explícito).
- `manifest.json` completo (278+ entradas) validado contra `art_manifest.schema.json` (ampliar el schema con `court_portrait` si el kind no existe).
- Previews de cada lote guardadas en `docs/qa/evidence/art_court/previews/` antes de pedir aprobación.
- Cierre: commit con los retratos aprobados + manifiesto + auditoría; **sin tag** (esto no es fase; el siguiente tag de fase será `gk2f-r5`).
- Reporte breve al usuario: nº de imágenes, coste total real, modelo usado y lista de assets con sus SHA-256.

## 5. Exclusiones

- No regenerar los 14 retratos de soberanos (ya son arte TSB aprobado).
- No tocar sprites, tiles ni iconos existentes.
- No usar el arte de este encargo para los escenarios 1402/1453.
- Nada de animaciones ni efectos en este encargo (van en la fase R5).
