# GDD — Motor GK2-Fiel (GK2F) v1.0
## Reimplementación clean-room de las mecánicas de Genghis Khan II (Koei, 1992)

**Proyecto:** GK2F — motor de gran estrategia por turnos fiel al comportamiento de GK2
**Fines:** Uso personal, sin fines comerciales
**Motor:** Godot 4.7.2 (GDScript tipado) + OhMyGame (OMG) como banco de trabajo del agente vía MCP
**Método:** REA (D-077) como especificación mecánica interna · código y contenido 100% originales
**Documento:** GDD v1.0 · 2026-12-28 · Autor: KIMI (verificador/diseñador del proyecto TSB)

---

## §0. Línea legal estricta (vinculante)

1. **Replicamos comportamiento, no expresión.** Se implementan las mecánicas, fórmulas, flujos de pantalla y estructuras de datos observadas en el REA. Nada más.
2. **Prohibido en producción, sin excepciones:** gráficos, sprites, retratos, tiles, fuentes, paletas, música, efectos, texto, nombres de campañas/personajes ficticios de Koei, y cualquier byte extraído de los archivos de GK2 (.EXE, .DAT, imágenes de disco). Esto incluye «recolorear», «escalar» o «trazar encima» assets de GK2.
3. **Todo asset se crea de cero** con el pipeline de arte del proyecto (estilo propio definido en §7). Las capturas de GK2 solo se usan como referencia verbal de composición («mapa con panel lateral derecho», «retrato arriba-izquierda»), nunca como insumo de producción.
4. Los nombres históricos reales (Gengis Kan, Tamerlán, etc.) son hechos históricos de dominio público y sí pueden usarse; el diseño concreto de escenarios, textos y valores de campaña es original.
5. Este documento y el código derivado son publicables. El REA_GK2_report.md sigue siendo local/gitignored y jamás se publica (regla D-077/D-078 inmutable).

---

## §1. Visión

Un jugador que conociera GK2 debe sentirse en casa en los primeros cinco minutos: ritmo por turnos trimestrales con cuatro estaciones nombradas, puntos de gobierno (PG) que limitan las órdenes, un consejo con cuatro ministerios, una familia con hijos que crecen, comercio con precios que varían por región, diplomacia de alianzas por años con tributo y vasallaje, y tres niveles de batalla que van del mapa táctico al duelo. Todo con arte, texto y música originales de estilo propio.

**Principio rector:** paridad de comportamiento verificable. Cada mecánica del §2 tiene un test de paridad.

---

## §2. Especificación mecánica de referencia (trazada del REA D-077, interno)

Tabla de comportamientos observados en GK2 que GK2F debe reproducir. Fuentes: REA completo (Ghidra, 1.427 funciones) y REA preliminar. Los «Unknown» del REA quedan como decisiones de diseño originales (§4.10).

| ID | Módulo GK2 | Comportamiento observado (REA) | Decisión GK2F |
|---|---|---|---|
| M-01 | Turno/estaciones | 4 estaciones nombradas con tinte cromático por estación; el trimestre es la unidad de acción | Igual: Primavera/Verano/Otoño/Invierno + tinte; HUD «{Estación} {Año}» |
| M-02 | Órdenes | Gating booleano por estado/turno (p. ej., una acción de consorte por trimestre); NO existe pool de puntos de acción separado de los PG | Mismo modelo: PG = presupuesto; flags booleanos por orden disponible |
| M-03 | PG | Los PG derivan de prestigio/rango del gobernante y limitan órdenes por trimestre | Fórmula propia equivalente: PG = 30 + floor(prestigio/10) + bonus − penalizaciones (validada en TSB) |
| M-04 | Consejo | 4 ministerios: Familia, Militar, Economía, Diplomacia; órdenes por menús anidados | Idéntica estructura de menús |
| M-05 | Economía/mercado | Mercado bloqueado sin mercaderes; 12 bienes; tabla de precios por cultura/región + recargo ~20%; función «mejor operación comercial» (0x2756E) | Mismas reglas: comerciantes requeridos, 12 bienes, zonas culturales con recargo, consejero determinista de mejor margen |
| M-06 | Precios | base_price por bien; precio regional = f(zona cultural, clima Köppen, escasez); recargo fijo sobre el mejor precio | Fórmula propia con misma forma funcional: precio = base × factor_zona × factor_clima × (1 + recargo si aplica) |
| M-07 | Unidades | Coste = factor × M × 15, con factores por tipo (3,4,4,8,5,6,6,15,8,9,11,12,13,13,14,12…); panel de unidad: Soldiers/Arms/Supply/Morale/Training | Misma curva de costes (factor×M×15) con factores propios calibrados a paridad; panel con hombres/armas/apoyo/moral/entrenamiento |
| M-08 | Salud | Body = salud actual/máxima del personaje | Campo vigor cur/max idéntico en semántica |
| M-09 | Familia | Matrimonio, fertilidad, hijos con educación, herencia | Mismo árbol y reglas; original TSB (D-020) ya las cubre |
| M-10 | Diplomacia | Alianzas por N años, tributo, vasallaje, soborno, ignorar | Mismas modalidades; duraciones en años con cuenta regresiva visible |
| M-11 | Gobernadores | Los vasallos/regiones pueden tener gobernador asignado | Igual: slot de gobernador por región, efecto propio calibrado |
| M-12 | Clima | Clasificación Köppen por región afecta producción/precios | Mismo uso: clase Köppen como dato por región |
| M-13 | Batalla N1 | Mapa táctico por regiones, ejércitos como grupos, movimiento por adyacencia | Igual |
| M-14 | Batalla N2 | Batalla campal con unidades y comandantes | Igual |
| M-15 | Batalla N3 | Combate cerrado estilo duelo por oleadas/cartas | Igual: cartas (carga, disparo, formación, finta, retirada), +1 carta si mayor Mando |
| M-16 | IA rival | Facciones rivales con scoring de agresividad/expansión | Scoring propio con comportamiento observable equivalente |
| M-17 | Guardado | SAVEDATA serializado con offset map conocido | Slots múltiples + autosave por trimestre + cabecera con versión |
| M-18 | Dificultad | Modo principiante con consejero/tutorial | Igual: consejero contextual activable |

**Unknowns del REA (familia/diplomacia/IA, fórmula de choque, main loop):** GK2F los resuelve con decisiones originales documentadas en §4.10 — no se inventa «paridad» donde el REA no llegó; se documenta como diseño propio.

---

## §3. Arquitectura técnica

- **Engine:** Godot 4.7.2, GDScript estáticamente tipado, renders 2D.
- **Repo:** nuevo, público (`gk2f`), sin ningún archivo derivado de GK2.
- **Autoloads:** `Engine` (loop, turno, PG, gating) · `State` (mundo: facciones, regiones, personajes, relaciones) · `Economy` (mercancías, precios, mercaderes, expediciones) · `Military` (ejércitos, reclutamiento, movimiento) · `Dynasty` (familia, herencia) · `Diplomacy` (tratados) · `Battle` (N1/N2/N3) · `AI` · `Save` · `UI` (navegación, consejero, ayuda contextual).
- **Data-driven:** todos los contenidos en JSON con schemas (`data/`: goods, units, regions, cultures, climates, characters, scenarios, events, help). Validación por pipeline (heredado del harness de TSB).
- **Pantallas:** máquina de estados con pila; cada pantalla del §5 es una escena; transiciones con resúmenes (boletín trimestral, fin de año, crónica).
- **RNG:** sembrado por partida, registrado en la cabecera de guardado (reproducibilidad de tests).
- **Guardado:** `user://saves/*.json` versionados; slot «autosave» escrito tras cada resolución de trimestre; slots nombrados múltiples.
- **Localización:** español primero, inglés segundo; textos en `data/text/`.

## §3.1 Rol de OhMyGame (OMG) + MCP

OMG es el **banco de trabajo del agente**, no el motor del juego:
- **Canvas de assets:** generación y organización de sprites/retratos/tiles/música (todo original).
- **`omg mcp`:** expone el estudio a DSH: el agente crea assets en el canvas y los vuelca al repo Godot.
- **Plugin Godot (`omg plugin add godot`):** puente editor para que el agente valide escenas y haga playtests desde OMG.
- **Loop de trabajo:** DSH escribe código → OMG genera/verifica assets → agente jueta una partida de humo vía MCP → informe de paridad.
- Verificación externa: KIMI contra este GDD (mismo protocolo §3.2 del proyecto TSB).

---

## §4. Sistemas de juego (detalle)

### 4.1 Turno, estaciones y PG
Trimestre = unidad de acción; 4 trimestres = año. Cada trimestre: fase de órdenes (gastando PG) → confirmación de órdenes → resolución → boletín → avance de estación con cambio de tinte. PG = 30 + floor(prestigio/10) + bonus − penalizaciones (paridad con curva observada; afinable tras playtest).

### 4.2 Órdenes y gating
Cada orden disponible tiene flag booleano por trimestre (M-02). Órdenes consumen PG; las de estado (casarse, educar, declarar guerra) tienen cooldowns. Confirmación previa con log de órdenes del trimestre (heredado de TSB D-081).

### 4.3 Consejo (4 ministerios)
- **Familia:** árbol, matrimonios, fertilidad, educación de menores, herencia.
- **Militar:** reclutar (coste factor×M×15), entrenar, disolver, mover, atacar (con declaración automática de guerra si no hay guerra, con confirmación), asignar comandantes y gobernadores.
- **Economía:** mercado (requiere mercaderes), asignación de población a oficios, expediciones comerciales, construcción.
- **Diplomacia:** alianza por años, tributo, vasallaje, soborno, romper/ignorar.

### 4.4 Economía y comercio
12 bienes con base_price; cada región pertenece a una **zona cultural** (tabla propia, misma forma que la 4×12 observada) y a una **clase Köppen**; precio regional = base × factor_zona × factor_clima × escasez; recargo ~20% en condiciones definidas. Mercaderes: capacidad limitada por facción; mercado bloqueado sin ellos; expediciones: enviar oro + mercader a región objetivo, retorno en N trimestres con ganancia según margen. Consejero determinista «mejor operación» (equivalente funcional a 0x2756E, sin RNG).

### 4.5 Militar
16 tipos de unidad en tabla propia (factores calibrados a la curva M×15; p. ej., milicia ligera factor 3 → élite pesada factor 15). Atributos por unidad: hombres, armas, apoyo, moral, entrenamiento, comandante (vigor cur/max, Mando). Mantenimiento por hombres. Movimiento por adyacencia con coste de terreno.

### 4.6 Familia y dinastía
Personajes con vigor (M-08), edad, rol; matrimonio con efectos diplomáticos; hijos con educación automática hasta mayoría; herencia con exclusión de cónyuge en fallback (regla ya probada en TSB D-068f). Peste/muerte por edad como eventos.

### 4.7 Diplomacia
Relaciones en rango continuo; guerra = estado explícito; alianzas con duración en años y cuenta regresiva en UI; tributo periódico; vasallaje con gobernador asignable; soborno con coste/opinión; casus belli por eventos.

### 4.8 Batallas (3 niveles)
- **N1 — Mapa:** regiones como nodos, ejércitos como fichas, movimiento por adyacencia, abastecimiento por clima.
- **N2 — Campal:** unidades en campo con sprites animados (frames propios), moral, terreno, comandante.
- **N3 — Combate cerrado:** duelo por cartas (carga/disparo/formación/finta/retirada); +1 carta para mayor Mando; heridas al comandante afectan vigor.
Transición N1→N2→N3 al entrar en contacto; retirada posible en cada nivel.

### 4.9 IA rival
Scoring por facción: agresividad = f(potencia militar relativa, oportunidad de frontera, casus belli, personalidad). Objetivos: expansiones por adyacencia, comercio si mercaderes, tratados si débil. Sin trampas de recursos; mismas reglas que el jugador.

### 4.10 Decisiones originales (Unknowns del REA)
Fórmula exacta de fertilidad, aceptación diplomática, choque de batalla y prioridades de IA: diseño propio documentado en `docs/decisions_gk2f.md`, calibrado por playtest hasta «sentirse como GK2». Criterio de calibración: un jugador experto de GK2 no debe notar diferencia de comportamiento en 100 años simulados.

---

## §5. Pantallas (flujo completo)

1. **Título:** Nuevo juego / Cargar / Opciones / Salir.
2. **Campañas:** 3 campañas originales con estructura GK2 (reinos seleccionables, año inicial, objetivo de unificación) + escenario libre.
3. **Mapa mundial:** mapa con regiones coloreadas por facción; panel lateral con retrato del gobernante, tesoro, PG; HUD «{Estación} {Año}» con tinte; acceso al consejo.
4. **Consejo:** 4 ministerios con menús anidados (estructura M-04).
5. **Mercado:** precios por región, consejero, expediciones; bloqueo sin mercaderes.
6. **Batallas N1/N2/N3:** layouts originales descritos por composición (panel de unidad con Soldiers/Arms/Supply/Morale/Training equivalentes).
7. **Boletín trimestral / Fin de año / Crónica:** resúmenes con histórico persistido.
8. **Guardar/Cargar:** slots múltiples + autosave.
9. **Ayuda contextual:** botón «?» por pantalla + tutorial con Consejero en dificultad principiante.

Ninguna pantalla replica píxeles de GK2: se describe composición y jerarquía de información; el estilo visual es el de §7.

---

## §6. Campañas (originales, estructura GK2)

- **Campaña A «La Encrucijada del Este»** (mapa estepario; 8 reinos seleccionables; unificación por coronas/prestigio).
- **Campaña B «Dos Coronas»** (Occidente 1337; heredada del diseño TSB — sin conflicto, es 100% original ya verificado).
- **Campaña C «El Ocaso y el Alba»** (1453; también del diseño TSB original).
Estructura por campaña: año inicial/final, facciones jugables, condiciones de victoria (coronas, prestigio, años, % de control), guion de eventos históricos con fuentes.

---

## §7. Arte y audio 100% originales (pipeline)

- **Sprites de unidad:** 64×64 y variantes, hojas de animación (marcha/idle/ataque/impacto/muerte, 13–15 frames) estilo pixel-art medieval propio — ya producido para TSB (51+184 frames), reutilizable/licenciable al proyecto.
- **Retratos:** 256×256 estilo miniatura iluminada con escudo heráldico (14 soberanos TSB + nuevos por campaña).
- **Tiles/mapas:** mosaicos originales por terreno; mapas de campaña dibujados desde cero sobre cartografía histórica de dominio público.
- **UI:** tipografía y widgets propios; paletas nuevas (nunca la paleta DOS de GK2).
- **Audio:** pistas CC0 ya creadas para TSB + nuevas; efectos propios.
- **Proceso en OMG:** cada asset se genera/edita en el canvas, se revisa contra la hoja de estilo, y solo entonces pasa al repo Godot. Hash SHA de cada asset registrado en `docs/art/manifest.json` (trazabilidad de originalidad).

---

## §8. Desarrollo con agentes (DSH + OMG + MCP)

- **Roles:** AG-0 gobierno/estado del repo y decisiones · AG-1 datos/schemas · AG-2 sistemas/loop · AG-3 UI/pantallas · AG-4 QA/paridad · AG-5 arte en OMG (canvas) · Kimi verificación externa.
- **Flujo por fase:** prompt KIMI → plan AG-0 → implementación → QA paridad → tag → verificación KIMI contra este GDD.
- **Paridad mecánica:** harness `tests/parity/*.gd`: un test por fila de la tabla §2 (costes M×15, recargo 20%, mercado bloqueado sin mercaderes, gating booleano, Body cur/max, alianzas por años…).

## §9. Criterios de aceptación (resumen)

1. Las 18 filas de paridad M-01…M-18 pasan en harness.
2. Cero assets derivados de GK2 (auditoría de hashes + revisión visual).
3. Loop completo jugable: campaña A de principio a victoria/derrota.
4. Guardado multi-slot + autosave funcional; carga de partidas antiguas sin ruptura.
5. Rendimiento: 60 fps en batalla N2 con 40 unidades.
6. GDD + Manual + ayuda contextual coherentes con el juego real.

## §10. Roadmap

| Fase | Contenido | Cierre |
|---|---|---|
| R0 | Instalación OMG+MCP, repo gk2f, harness base | tag `gk2f-r0` |
| R1 | Núcleo: turno/estaciones/PG, mapa, consejo navegable | tag `gk2f-r1` |
| R2 | Economía paridad M-04…M-06, mercado, expediciones | tag `gk2f-r2` |
| R3 | Militar M-07 + batallas N1/N2/N3 | tag `gk2f-r3` |
| R4 | Familia, diplomacia, gobernadores, IA | tag `gk2f-r4` |
| R5 | Campañas, eventos, tutorial, pulido | tag `gk2f-r5` |
| R6 | Auditoría de paridad 100 años simulados + verificación KIMI | tag `gk2f-1.0` |
