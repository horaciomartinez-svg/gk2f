# GDD — The Sovereign's Blood 2 (TSB-2) v1.0
## Contenido del juego sobre el motor GK2F — Guerra de los Cien Años, 1337-1453

**Proyecto:** TSB-2 · **Motor:** GK2F (GDD v1.0) · **Motor técnico:** Godot 4.7.2 · **Banco de trabajo:** OMG + MCP
**Documento:** v1.0 · 2026-12-28 · Autor: KIMI · Uso personal, sin fines comerciales, contenido 100% original

---

## §0. Relación con el GDD del motor

Este documento es la **capa de contenido**; el GDD `GDD_Motor_GK2_Fiel_v1.md` es la **capa de motor**. Regla de reparto:
- ¿Cómo funciona algo? → GDD del motor (paridad M-01…M-18).
- ¿Con qué datos, personajes, mapa, arte y textos? → este documento.

TSB-2 es el primer *content pack* del motor GK2F, instalado en el mismo repo `gk2f` bajo `content/tsb/` (datos, escenas de contenido, arte importado y textos). El motor nunca referencia contenido por nombre; consume `data/` + `content/<pack>/`. Un segundo pack (campanas esteparias originales del §6 del motor) podrá coexistir sin cambios de código.

Línea legal: idéntica al §0 del motor — cero assets/texto/datos de Koei; todo el contenido TSB ya es 100% original y verificado; el REA sigue local y jamás publicado.

---

## §1. Visión e identidad

«The Sovereign's Blood» puesto al estándar GK2: el jugador gobierna una dinastía durante la Guerra de los Cien Años en el mapa de Europa de 1337. Mismo ritmo, mismos menús, mismo comercio y mismos tres niveles de batalla que el motor — pero con el mundo, los rostros y las unidades del proyecto TSB: mapa de Europa por regiones, 14 retratos de soberanos estilo miniatura iluminada, 17 unidades de la época (arqueros largos ingleses, caballeros, bombardas…), 6 pistas musicales originales y guiones de eventos históricos con fuentes.

**Sensación buscada:** un veterano de GK2 selecciona «Dos Coronas» y en cinco minutos está dando órdenes en su consejo; un jugador nuevo llega con el tutorial del Consejero (dificultad principiante).

### 1.1 Norma de oro — paridad mecánica al 100% con GK2 (obligatoria)

Esta norma manda sobre cualquier otra decisión de diseño de TSB-2:

1. **Mecánicas, menús y batallas se comportan como los de GK2.** La referencia normativa es la tabla de paridad **M-01…M-18** del GDD del motor, trazada del REA (D-077): ritmo trimestral con 4 estaciones nombradas y su tinte; PG y gating booleano de órdenes (sin pool de puntos); estructura y profundidad de menús del consejo (4 ministerios anidados); comercio con 12 bienes, tabla de precios por cultura, recargo ~20%, mercaderes obligatorios y consejo de mejor operación; coste de unidades factor×M×15 con el panel hombres/armas/apoyo/moral/entrenamiento y comandante con vigor; diplomacia de alianzas por años con tributo, vasallaje y soborno; gobernadores; las **tres batallas y sus transiciones** (N1 mapa por adyacencias → N2 campal → N3 combate cerrado por cartas); guardado. Ningún sistema del pack se da por terminado sin su **test de paridad** en el harness del motor.
2. **Regla de los Unknowns (honestidad de paridad):** donde el REA no desveló la fórmula exacta (fertilidad, aceptación diplomática, choque de batalla, prioridades de IA, main loop), no se afirma paridad: se diseña un equivalente propio calibrado al «criterio del veterano» — un experto de GK2 no debe notar diferencia de comportamiento en 100 años simulados (auditoría R6). Cada equivalente queda documentado en `docs/decisions_gk2f.md` como diseño propio.
3. **Lo que jamás se copia** (línea legal inmutable): gráficos, píxeles, paletas, fuentes, música, efectos, textos, nombres de campañas/personajes ficticios de Koei y cualquier byte de sus archivos. En documentación interna de especificación se puede escribir «equivalente a la pantalla X de GK2» como descripción de comportamiento; **en el juego todo texto, nombre y arte es original**.
4. **El contenido TSB no sustituye mecánica:** mapa, retratos, unidades y eventos cambian la piel; si una mecánica del motor choca con un dato del pack (p. ej., un bien sin zona cultural), se corrige el dato del pack, nunca se rebaja la paridad del motor.

## §2. Trasvase de contenido desde el repo TSB

El repo TSB se lee **solo como referencia** (regla inmutable: intacto, sin .git). Todo lo reutilizado se **copia** a `content/tsb/` y se audita:

| Contenido TSB | Estado de originalidad | Uso en TSB-2 |
|---|---|---|
| Mapa de regiones 1337 (~60 regiones, adyacencias, terreno, Köppen) | 100% original (diseñado desde cartografía histórica de dominio público) | Base del mapa mundial; se expande a 70-75 regiones para fronteras jugables |
| `characters.json` (14+ soberanos con retratos) | 100% original | Plantilla de dinastías iniciales |
| Retratos 14 × 256×256 (miniatura iluminada + heráldica) | Arte KIMI original | Retratos de gobernantes y consejeros |
| Sprites 17 unidades (51 marcha ×3 + 184 frames combate) + 3 proyectiles | Arte KIMI original | Batallas N2/N3 |
| Tiles N3 (12 mosaicos: río, puente, villa…) | Arte KIMI original | Campo de batalla N3 |
| 6 pistas musicales CC0 (firmadas TSB) | 100% original | Estrategia, consejo, batallas |
| Bienes (10) + comerciantes + expediciones | 100% original | §5 (se amplía a 12) |
| Decisiones de diseño D-069…D-083 (fórmulas PG, gating, economía) | 100% original | Semilla de calibración del motor |
| Sistema de ayuda contextual 18 pantallas + Manual | 100% original | Adaptado a packs |

**Auditoría de entrada:** cada archivo importado se registra en `content/tsb/IMPORT_MANIFEST.md` con SHA-256 y origen (repo TSB, ruta, commit/tag `fase-5a`). Nada entra sin manifest.

## §3. Campañas

### 3.1 Campaña MVP — «Dos Coronas» (1337-1399)
- **Facciones jugables (8):** Inglaterra, Francia, Castilla, Aragón, Sacro Imperio, Hungría, Bohemia, Polonia.
- **Facciones IA (8+):** Escocia, Papado, Génova, Venecia, Milán, Florencia, Borgoña, Nápoles.
- **Victoria:** 2 coronas, prestigio 500, mantener condición 10 años, 70 % de control (heredado del diseño TSB).
- **Eventos históricos con fuentes** (guion `content/tsb/data/events_1337.json`, trigger `war`/`year_reached`, efectos del motor): Sluys 1340, Crécy 1346, toma de Calais 1347, **Peste Negra 1347-1351** (hook de mortalidad dinástica del motor), Poitiers 1356, Brétigny 1360, Nájera 1367, Cisma de Occidente 1378, guerra civil castellana, etc. (12-16 eventos; cada `news` con URL de fuente histórica).
### 3.2 Campañas postergadas (fuera de alcance, datos preparados)
- «El Resplandor del Este» (1402-1420) y «El Ocaso y el Alba» (1453-1480): **congeladas** por directiva del usuario; la estructura de datos del pack las admite sin cambios de motor. Flag `ENABLED_CAMPAIGNS = ["dos_coronas_1337"]`.

## §4. Facciones, personajes y dinastías

- Cada facción: id, nombre propio original del proyecto (ya verificado), color, cultura (§5.2), lista inicial de regiones, tesoro, ejércitos iniciales, gobernante con **retrato 256×256** y stats (Mando, vigor cur/max M-08, edad, familia).
- Dinastía: cónyuge, hijos con educación automática, herencia (fallback sin cónyuge, regla D-068f del proyecto TSB ya probada).
- Los nombres son históricos reales (hechos de dominio público); el diseño concreto, relaciones iniciales y textos son originales del proyecto TSB.

## §5. Economía (12 bienes, paridad M-04…M-06)

### 5.1 Bienes (`content/tsb/data/goods.json`)
| Bien | base_price | producido por | usado por |
|---|---|---|---|
| grano | 10 | llanuras/extensos cultivos | consumo, apoyo |
| pescado *(nuevo)* | 12 | costa | consumo |
| sal | 15 | costa/marismas | conservación |
| madera | 15 | bosque | construcción, armas |
| lana | 25 | pastos | comercio |
| vino | 30 | colinas templadas | prestigio |
| hierro | 35 | montaña/taller | armas |
| pieles | 40 | frío/bosque | prestigio |
| armas | 60 | taller | reclutamiento (D-070) |
| caballos | 60 | estepa/pastos | caballería (D-070) |
| seda *(nueva)* | 70 | rutas orientales (import) | prestigio |
| especias | 80 | lejano oriente (import) | prestigio |

### 5.2 Zonas culturales y clima
6 zonas culturales (misma forma funcional que la tabla 4×12 del REA, extendida a lo europeo): **occidental, ibérica, italiana, balcánica, esteparia, mameluca**; cada región además tiene clase **Köppen** (af, cfb, dfb, bsk, csa, dfc…) que modifica producción y precio (M-06). Recargo ~20 % en las condiciones definidas por el motor. La tabla de factores zona×bien es dato calibrable (`goods_culture.json`) con test de paridad.

### 5.3 Comercio
Mercaderes requeridos (M-05), consejero determinista de mejor operación (M-05/M-06), expediciones con oro + mercader → retorno en N trimestres con ganancia según margen. Calibración anclada a TSB: precio base armas 60,00; rango grano 10 → especias 80.

## §6. Militar — 17 unidades (`content/tsb/data/units.json`)

Coste = **factor × M × 15** (M-07), factores calibrados a la curva observada (3→15):

| Tipo | Unidades | factor | notas |
|---|---|---|---|
| Infantería ligera | milicia lancera (3), piquero (4), espadachines (4) | 3-4 | pool regional |
| Infantería pesada | hombres de armas a pie (8), alabarderos (5) | 5-8 | consumen **armas** |
| Caballería | sargento a caballo (5), caballería ligera (6), caballeros teutónicos (15), mamelucos (9) | 5-15 | consumen **caballos** |
| A distancia/artillería | ballesteros (6), arqueros largos (6), arcabuceros (11), jenízaros (12), caballería de estepa (8), bombardas (13), carros husitas (14) | 6-14 | 15 frames (D-065) |

Atributos por unidad (panel M-07): hombres, armas, apoyo, moral, entrenamiento; comandante con vigor cur/max y Mando; mantenimiento por hombres; movimiento por adyacencia con coste de terreno. Sprites y animación: los 51+184 frames originales ya producidos; manifiesto con SHA-256 en `content/tsb/art/manifest.json`.

## §7. Batallas (N1 mapa / N2 campal / N3 cerrado)

- **N1:** mapa de regiones del pack; ejércitos como grupos; abastecimiento por Köppen.
- **N2:** campo con los sprites y animaciones del pack; terreno por tiles propios.
- **N3:** combate cerrado por cartas (carga, disparo, formación, finta, retirada) sobre los 12 mosaicos; +1 carta si Mando mayor (regla ya implementada en TSB).
Transiciones N1→N2→N3; retirada posible en cada nivel.

## §8. UX y legibilidad (heredado del estándar TSB Fase 5A)

Se exige desde el MVP del pack: HUD «{Estación} {Año} — Tesoro — PG» con tinte por estación; boletín trimestral ≥5 categorías; Crónica anual con histórico persistido; repaso «¿Confirmas tus órdenes?»; Consejero comercial determinista + conmutador; ayuda contextual «?» por pantalla (18 claves adaptadas al pack); tutorial del Consejero en dificultad principiante; guardado multi-slot + autosave por trimestre.

## §9. Audio
6 pistas CC0 ya producidas: menú/título, mapa estratégico (2 variantes), consejo, batalla N2, batalla N3. Efectos: se producirán en fase de pulido (originales).

## §10. Datos y schemas del pack
`content/tsb/data/`: `campaign.json`, `factions.json`, `regions.json` (con `adjacent`, `terrain`, `koeppen`, `culture`, `buildings`), `characters.json`, `goods.json`, `goods_culture.json`, `units.json`, `events_1337.json`, `help.json`, `tutorial.json`, `texts/` (es, en). Cada dataset con schema en `content/tsb/schema/` y validación por pipeline del motor.

## §11. Roadmap del pack (alineado al motor)

| Fase motor | Entregable TSB-2 |
|---|---|
| R1 núcleo | Datos mínimos jugables: 12 regiones de muestra del mapa 1337, HUD con identidad TSB |
| R2 economía | 12 bienes + zonas culturales + mercaderes/expediciones calibrados |
| R3 militar+batallas | 17 unidades importadas con manifiesto; N1/N2/N3 con arte del pack |
| R4 familia+diplomacia | Dinastías 1337, alianzas por años/tributo/vasallaje/soborno |
| R5 campañas+pulido | «Dos Coronas» completa + eventos; tutorial; Manual del Jugador |
| R6 paridad | Simulación 100 años; verificación KIMI contra ambos GDD |

---

## §12. Retratos de corte — cableado R6 (2026-12-29)

- **Pool:** 140 retratos `content/tsb/art/portraits/court/<faction>_<role>.png` (`manifest.assets`, kind `court_portrait`, approved:true), 14 facciones × 10 roles: `general_veteran`, `general_joven`, `capitan`, `consejero`, `noble_hombre`, `dama`, `cortesana_joven`, `heredero`, `heredera`, `nino`.
- **Mapeo en datos:** `content/tsb/data/court_portraits.json` (28 reglas ordenadas `when` → `pool_role`, alias es/en, pistas de sexo, `faction_overrides`, path_template); helper `ui/court_portrait_map.gd` (determinista, caché, fallback seguro). La UI no hardcodea el mapeo.
- **Reglas:** gobernante sin retrato TSB → `noble_hombre`/`dama`; cónyuge → `noble_hombre`/`cortesana_joven` (≤29)/`dama`; hijos → `nino` (<16), `heredero`, `heredera`; pariente/cortesano → `consejero` (varón ≥50), `noble_hombre`, `cortesana_joven` (≤27), `dama`; gobernador → `noble_hombre`/`dama`; comandante → `general_veteran` (≥45), `general_joven` (≤34), `capitan` (35–44), `dama`. Los 14 retratos TSB de gobernantes se conservan; el pool cubre al resto de personajes (corte, hijos, cónyuges, gobernadores, comandantes). `map_screen.gd` mantiene el placeholder de iniciales del gobernante heredado por contrato R4.
- **Limitación:** el pool no tiene rol militar femenino ni consejera ni niña; mujeres comandantes/consejeras → `dama`; menores → `nino` (añadir un rol solo requiere una regla en el JSON). Detalle y tablas por facción en `docs/qa/evidence/r6/portraits_report.md`.
