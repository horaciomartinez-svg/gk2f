# Prompt para DSH — GK2F R7: Dictamen del usuario tras prueba en vivo e instrucciones de mejora

**Destinatario:** Equipo DSH (entorno DeepSeek Harness, Godot 4.7.2 / GDScript)
**Fecha:** 2026-12-30
**De:** Horacio (dictamen tras prueba en vivo)
**Auditoría previa:** R6 APROBADO CON OBSERVACIONES (tag `gk2f-r6`)
**Línea base de este prompt:** `gk2f-r6` (verificado contra el repo público `horaciomartinez-svg/gk2f`)
**Idioma de trabajo:** Español en todos los reportes, nombres de fase, evidencias y prompts.

---

## 0. Contexto y marco obligatorio

El usuario probó GK2F en vivo sobre el tag `gk2f-r6` y emitió su dictamen. Las 10 instrucciones siguientes son **órdenes explícitas del usuario** y deben implementarse en su totalidad. No reinterpretar el alcance sin avisar antes.

### Reglas inmutables (se mantienen verbatim)

1. **100 % original (jamás Koei).** Ningún asset, texto, código, dato ni diseño de Koei puede entrar al repo.
2. **REA nunca leído/copiado/publicado** — ver §9: el usuario ha autorizado expresamente un análisis comparativo local de solo lectura; **nada** de REA se copia, versiona ni publica. La regla de no-copia/no-publicación se mantiene intacta.
3. **Arte OMG con manifest SHA-256 + prompt + aprobación por preview.** Todo arte nuevo queda `approved:false` hasta aprobación explícita del usuario.
4. **Directiva de ahorro.** Minimizar costos de generación (API de arte/audio); reutilizar activos existentes aprobados cuando sea posible.
5. **Clave OpenRouter nunca commiteada.** Se lee en ejecución de `C:\Users\horac\.ohmygame\provider-keys.json`; jamás imprimir, versionar ni incluir en evidencias.
6. **Escenarios 1402/1453 congelados.** No tocar datos de escenario salvo corrección de bug demostrado.
7. **TSB (primera versión) solo lectura.** Análisis comparativo permitido; ninguna escritura en esa carpeta.
8. **Solo MCP ohmygame en DSH.**
9. **Entregables en español**, en los canales acordados, con REF tags cuando aplique.
10. **Avisar antes cualquier desviación de modelo / parámetros / alcance.**

### Puntos abiertos de R6 que siguen vigentes

- Los **8 SFX de batalla** (`content/tsb/art/manifest.json` → `manifest.battle_audio`, todos `approved:false`) siguen pendientes de escucha y aprobación del usuario. No tocar ese bloque salvo que el usuario indique lo contrario.
- Música del intro: Cantiga de Santa María nº100 es provisional; pendiente canción CC0 del usuario para re-mux sin re-encode.

---

## 1. Música de fondo (misma selección de TSB)

**Instrucción:** No hay música de fondo en el juego. Debe activarse la música que **ya seleccionamos para TSB**: las 6 pistas originales CC0 existentes (fase-3.3), pendientes solo de cableado.

- Localizar las 6 pistas en `content/tsb/` (o el directorio que corresponda según el árbol de arte TSB) y verificar que estén en el manifest con SHA-256.
- Cablear loop de fondo por pantalla: mapa del reino (pantalla principal), menús de gestión (población, economía, familia, diplomacia, militar), y preferentemente batalla (si alguna pista aplica; si no, dejar silencio de batalla documentado y pedir pista adicional solo si el usuario lo aprueba — directiva de ahorro).
- Volumen coherente con el resto del audio (referencia −14 LUFS ya usada en R6), con control de volumen en Opciones si no existe.
- **Criterio de aceptación:** al iniciar el juego y navegar por las pantallas principales se escucha música de fondo continua en loop, sin cortes ni solapamientos, con las 6 pistas usadas según corresponda. Evidencia: capturas/log de reproducción y diff de wiring. Todo asset musical queda `approved:false` salvo los ya aprobados; **si las 6 pistas ya fueron aprobadas en fases anteriores, citar el manifest**.

## 2. Consejero estilo GK2

**Instrucción:** Debe existir un consejero como en GK2, cuyo retrato aparezca desde el mapa. Ya existen los consejos en dificultad principiante; falta el personaje.

- **Retrato del consejero visible desde el mapa del reino** (usar el pool de retratos R6: `content/tsb/data/court_portraits.json`, primera coincidencia, fallback documentado).
- El consejero debe **proponer realizar las acciones por el soberano**, como en GK2. En **cada menú** principal, el consejero propone **una acción con resultado positivo**, por ejemplo:
  - Familia/educación: proponer que el soberano eduque a su hijo (educar heredero).
  - Diplomacia: proponer una alianza con otro reino concreto (con objetivo razonado).
  - Economía: proponer enviar una expedición de mercaderes.
  - Militar: proponer reclutamiento/entrenamiento según contexto.
- Las propuestas deben ser **accionables**: un botón "Hacerlo" / "Ejecutar" que realice la acción (o la encole al turno), no solo texto descriptivo.
- En dificultades superiores el consejero puede reducirse a consejo sin ejecución directa (definir comportamiento y justificar; si se desvía del alcance, avisar antes).
- **Criterio de aceptación:** en el mapa se ve el retrato del consejero; en cada menú principal aparece su propuesta con acción ejecutable; headless tests + UI smoke verifican que ejecutar la propuesta produce el efecto declarado (ej.: educación del heredero incrementa su atributo correspondiente).

## 3. Diplomacia — Alianza: estado persistente y bug de repetición

**Instrucción:** En Diplomacia → Alianza, si se propone una alianza y la otra parte la aprueba, **debe aparecer que ya son aliados y por cuántos años**. **Bug:** actualmente se le puede proponer una alianza varias veces al mismo reino.

- Al aceptarse una alianza: mostrar en la ficha de relación "Aliados (X años restantes)" y reflejarlo en el listado de relaciones.
- **Bloquear propuestas repetidas**: si ya existe alianza vigente (o propuesta pendiente) con ese reino, la opción de proponer alianza debe estar deshabilitada con el motivo visible.
- Definir duración estándar de alianza (proponer valor consistente con el diseño existente de Diplomacy; documentar elección) y su expiración por trimestres/años de juego.
- Tests: aceptación → estado visible; propuesta duplicada → bloqueada; expiración → vuelve a ser proponible.
- **Criterio de aceptación:** evidencia UI (capturas) + tests headless del flujo completo.

## 4. Asignación de población por actividad económica

**Instrucción:** En GK2 y en la primera versión de TSB se podía seleccionar el **porcentaje de la población dedicada a cada actividad económica** (agricultura, artesanos, comercio, etc.). En GK2F no existe. Debe implementarse, y debe **tener impacto en la producción de cada región**.

- Por cada región/provincia: sliders o asignador porcentual entre actividades económicas (agricultura, artesanía, comercio, y las que el modelo económico actual defina; si el modelo tiene menos rubros, avisar antes de ampliarlo).
- **Impacto real en producción**: la distribución porcentual altera los rendimientos de la región (fórmulas nuevas o ajuste de las existentes en `Economy`); documentar la fórmula.
- Persistencia en save (SAVE_VERSION bump si cambia el esquema; migración de saves antiguos a valores por defecto).
- **Criterio de aceptación:** asignar 100 % a agricultura vs. 100 % a comercio produce rendimientos medibles y distintos por región; tests headless de la economía + capturas del menú.

## 5. Ejércitos iniciales y conteo real de batallones

**Instrucción:** En el menú Militar → Ejércitos se debe **iniciar con al menos un ejército en la región principal del reino** (como en TSB v1). Actualmente se inicia sin ejércitos ni batallones. Además, el ejército formado muestra "batallón con 100 % de salud"; **establecimos que todos los batallones son de 200 miembros y debe aparecer el número actual de soldados** (p. ej., `200/200`, bajando a `134/200` tras bajas), no un porcentaje de salud.

- Semilla de partida: crear ejército inicial con batallón(es) de 200 en la capital/provincia principal, coherente con el presupuesto y balance iniciales del escenario (documentar composición).
- UI de Ejércitos: `tipo de unidad · N_actual/200 · moral · estado` por batallón.
- Ajustar textos existentes que muestren porcentaje de salud en el contexto de tropas (si el porcentaje se usa para otra cosa, distinguir claramente).
- **Criterio de aceptación:** nueva partida muestra ≥1 ejército en la región principal; cada batallón muestra soldados actuales/200; tests + capturas.

## 6. Reclutamiento: 4 batallones por provincia por trimestre; menús más visuales

**Instrucción:** En Reclutar Tropas, el límite actual de **1 batallón por provincia por trimestre es un error**; debe permitirse **4 batallones por provincia por trimestre**. Además, **los menús deben ser más visuales**: si tengo arqueros y piqueros, deben aparecer **los sprites de las unidades** y decirme **cuántos batallones tengo de cada tipo**.

- Corregir el límite de reclutamiento a 4/provincia/trimestre (raíz en `Military`/turn engine; verificar que el contador es por provincia y por trimestre de juego).
- Menús de unidades con sprites existentes (arte ya aprobado si existe; si falta sprite de algún tipo de unidad, pedir generación bajo regla de manifest/aprobación y **con aviso previo por costo** — directiva de ahorro) y conteo de batallones por tipo.
- **Criterio de aceptación:** reclutar 4 batallones en una misma provincia en el mismo trimestre funciona; el 5º en el mismo trimestre es rechazado con mensaje claro; el contador se reinicia al cambiar de trimestre; UI muestra sprites + conteos por tipo.

## 7. Entrenamiento de tropas y compra de armas

**Instrucción:** En GK2 se puede **entrenar tropas** para mejorar su desempeño y **comprar armas**. En GK2F debe existir: entrenamiento que mejore atributos del batallón (moral, disciplina, efectividad — definir contra las fórmulas existentes) y compra de armamento. Caso concreto: **los arqueros se pueden quedar sin flechas**, por lo que la compra de armas/munición es necesaria.

- Sistema de entrenamiento por batallón o por tipo de unidad (costo en PG/oro y tiempo; efectos medibles en batalla).
- Armería/compra de armas: stock de armas o munición por ejército/batallón; los arqueros consumen flechas en batalla y sin munición su efectividad cae (definir penalización; documentar).
- UI: menú de entrenamiento y de armería con efectos y costos visibles.
- Balance: documentar costos y efectos; nada de escenarios congelados salvo bug demostrado.
- **Criterio de aceptación:** entrenar mejora métricas medibles; batallón de arqueros sin flechas sufre penalización definida; tests headless + capturas.

## 8. Análisis comparativo TSB v1 vs GK2F

**Instrucción:** En `C:\Proyectos\TSB` está la primera versión de TSB. DSH debe realizar un **análisis comparativo e integrar un MD con las diferencias**.

- Alcance: inventario de funcionalidades de TSB v1 (lectura únicamente — la carpeta es de solo lectura) vs. GK2F actual: sistemas presentes/ausentes, comportamientos distintos, datos de escenario comparables.
- Entregable: MD en español con tabla/secciones de diferencias, priorización sugerida (alta/media/baja) y referencia a cuáles de estas instrucciones (§1–§7, §9) ya las cubren.
- **Criterio de aceptación:** MD completo, con evidencia de qué archivos de TSB v1 se inspeccionaron (rutas, no volcados masivos).

## 9. Ingeniería inversa de REA (GK2) para análisis comparativo — SOLO LECTURA, con autorización explícita del usuario

**Instrucción:** El usuario ordena: "Quiero hacer una ingeniería de reversa con REA de GK2 para hacer un análisis comparativo de todas las diferencias con GK2F, el juego actual, para definir las mejoras por realizar." Los archivos están en `C:\Proyectos\TSB\genghis-khan-ii-clan-of-the-grey-wolf`.

**Marco legal/reglas (obligatorio, verbatim en sustancia):**
- Esta instrucción **autoriza explícitamente** el análisis local de los archivos REA **a título comparativo y de solo lectura**, y **supersede en este punto específico** la regla histórica "REA nunca leído". El usuario es el titular de dicha autorización.
- **Se mantiene intacto lo demás:** ningún archivo, dato, texto, asset ni código de REA se copia, transforma, versiona ni publica en el repo de GK2F ni en ningún entregable. El juego permanece **100 % original (jamás Koei)**. Los resultados del análisis son documentación de diseño (comportamientos, fórmulas *reimplementadas desde cero*, listas de features), no material REA.
- Análisis documentado: inventario de sistemas de GK2 (mapa, economía, batalla, diplomacia, familia, IA), mecánicas distinguibles y brechas vs. GK2F; donde GK2F difiera, proponer mejora alineada a §1–§7.
- Entregable: MD comparativo GK2 (REA, observado) vs. GK2F, en español, que alimente el backlog de mejoras.
- **Criterio de aceptación:** MD entregado; constancia de que el análisis fue solo lectura; cero adiciones de material REA al repo (verificable: ningún commit con contenido REA).

## 10. Requisitos transversales de entrega

- **Tag de entrega:** `gk2f-r7` (o el siguiente disponible), con evidencias en `docs/qa/evidence/r7/` (logs, capturas, SHA256SUMS, métricas), siguiendo el patrón R5/R6.
- **No regresiones:** suite completa en verde (headless + UI smoke; referencia R6: 121/0 headless, 161/0 UI smoke antes de los nuevos módulos). Todo módulo nuevo trae sus tests.
- **Saves:** si cambia el esquema, bump de SAVE_VERSION con migración.
- **Reportes en español**, indicando por cada ítem: qué se hizo, qué se verificó, límites y desviaciones (con aviso previo, no posteriore).
- **Directiva de ahorro:** justificar cualquier gasto nuevo de generación (arte/audio) y avisar antes de incurrirlo.

---

*Prompt integrado por KIMI a partir del dictamen del usuario del 2026-12-30, con observaciones de la auditoría R6 y las reglas inmutables vigentes.*
