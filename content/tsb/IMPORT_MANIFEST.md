# IMPORT_MANIFEST — content pack TSB-2 (Fase R2)

**Fecha:** 2026-12-28T23:07:25-06:00
**Origen (solo lectura):** `C:\Proyectos\TSB\sovereigns-blood` — commit `b9edaf6`, tag `fase-5b` (verificado con `git -C ... log -1` y `describe`).
**Destino:** `C:\Proyectos\gk2f\content\tsb\`.
**Regla:** TSB no se modificó; este manifiesto registra los archivos transferidos/derivados y sus SHA-256. No se leyó, copió ni publicó `REA_GK2_report.md` ni ningún archivo de `TSB/sovereigns-blood/docs/rea/`.

## Transferencias y derivaciones

| Archivo origen (TSB) | SHA-256 origen | Archivo destino | SHA-256 destino | Transformación |
|---|---|---|---|---|
| `sovereigns-blood/data/regions.json` | `78d94dbd32cedcbfc6de6262a128047663cbfae4a3a152d64f5b77743564dd6b` | `content/tsb/data/regions.json` | `dc9b76956343f44a82863f849dd24605174abefa85e8a1a4a554d71963db0b19` | Se conservan id, nombre, terreno, adyacencias, dueño 1337, población, riqueza, ciudad y edificios económicos iniciales; se añaden cultura, Köppen y anclas poligonales desde `map_borders.json`; se excluyen los años 1402/1453. |
| `sovereigns-blood/data/map_borders.json` | `c6969539e6378739e65f9e90a311b866f6ebe87ca023a4e027e94d9826002bd2` | `content/tsb/data/regions.json` (anillos 1337) | `dc9b76956343f44a82863f849dd24605174abefa85e8a1a4a554d71963db0b19` | Solo se transfiere `years.1337`; los anillos normalizados se escalan al lienzo 1000×760 y los centros pasan a `label_pos` (verificado dentro del polígono). |
| `sovereigns-blood/data/factions.json` | `d32d673b86b172fcd9eece3784372cd86b1cd35a8d634417bbde06c9b9c9251c` | `content/tsb/data/factions.json` | `ebf3566bb9d13ee5ecc75f4e5ebcefefc2d7062b48a497898f81ca17e7e371fc` | Solo las 14 facciones con regiones en 1337; se conservan id, nombre, color, capital y cultura asignada; se añaden tesoro, prestigio, mercaderes y `playable` (solo Francia). La capital de HRE se ajusta a `region_renania` porque `region_praga` pertenece a Bohemia en 1337. |

## Datos originales R2 (no transferidos de TSB)

- `goods.json`, `economy.json`, `culture_zones.json`, `campaigns.json` y `text/es.json` son de nueva creación para R2 (precios ancla del GDD TSB-2 §5.1, factores y reglas de economía originales).
- `sovereigns-blood/data/trade_goods.json` de TSB **no** se transfiere: usaba 10 bienes y precios antiguos; R2 usa los 12 precios ancla exigidos por el prompt.

## Hashes de los datasets R2

| Archivo | SHA-256 |
|---|---|
| `content/tsb/data/regions.json` | `dc9b76956343f44a82863f849dd24605174abefa85e8a1a4a554d71963db0b19` |
| `content/tsb/data/factions.json` | `ebf3566bb9d13ee5ecc75f4e5ebcefefc2d7062b48a497898f81ca17e7e371fc` |
| `content/tsb/data/goods.json` | `11979f7a995a794f9b7b79e0c5a44eb04fd44d7c2d2be4b127349e3cb5b0e074` |
| `content/tsb/data/economy.json` | `4ddcf41897fb5ae09ad15b16f8e355722951c18c49a0a12342db7958ad113eff` |
| `content/tsb/data/culture_zones.json` | `757eca0bc3e9d6c8829cea9efcbcf9bfabefb97402ac4d12428b06ce483c3740` |
| `content/tsb/data/campaigns.json` | `dbb91e1b53aa6e64ff60520afca55e132c1b41c318e3b68830698501d2fa23f9` |
