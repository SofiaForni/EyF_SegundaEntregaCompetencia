# Kit EPIC entrega — EPH (wf-epic sin `internet`, con `_avgh`) prediciendo 202108, 10 primigenias

Mismo `wf_epic.R` que `kit_epic_hist` (las `EPH_` de validación): sin `internet` ni sus lags/deltas/promedio, con `_avgh` por variable, misma BO (18 evaluaciones), 32 árboles y 32 hojas, 128 semillas. Mismo esquema de meses, con T = 202108:

| | meses |
|---|---|
| train BO | 201901–202104 |
| valida BO (ganancia) | 202106 |
| train final | 201901–202106 |
| predice | 202108 (sin clase) |

Único cambio en el `.R` (marcado `EPE:`): como 202108 no tiene clase, no se calcula ganancia por semilla y la celda 86 escribe **`pred_entrega_202108.csv`** (`numero_de_cliente, foto_mes, prob_<semilla>` ×128, `prob`) y `resultado_primigenia.csv` con los datos de la BO. El corte (cantidad de envíos) y el peso de la mezcla se eligen en la Mac con las `EPH_` de validación.

Corridas `EPE_`, en `~/epe` de la VM, primigenias = las de `ENT_` pri01–10:

| Corrida | Primigenia |
|---|---|
| `EPE_pri01_106937` | 106937 |
| `EPE_pri02_388897` | 388897 |
| `EPE_pri03_458239` | 458239 |
| `EPE_pri04_587429` | 587429 |
| `EPE_pri05_312311` | 312311 |
| `EPE_pri06_394507` | 394507 |
| `EPE_pri07_687691` | 687691 |
| `EPE_pri08_207509` | 207509 |
| `EPE_pri09_539351` | 539351 |
| `EPE_pri10_455993` | 455993 |

**RAM:** el train final llega a 202106 (dos meses más que la validación de 202106): se esperan ≈ 85–100 GB. **VM de 128 GB.** **Tiempo:** 4–5 h por corrida en 8–12 vCPU, las 10 ≈ 2 días.

## Para la IA que ayude a correr esto
- **No modificar** nada en la VM. Este kit se genera con `scripts_locales/armar_kit_epic_entrega.py` a partir de `kit_epic_hist/`.
- Si algo falla: no corregir. Mostrar el final de `~/epe/exp/<NOMBRE>/corrida.log`.
- No borrar ni pisar `~/epe/exp/` ni las carpetas de otros kits. **Una sola cadena por VM.**

## Pasos
1. Subir `kit_epic_entrega.zip` al home, bajar el dataset y preparar: `cd ~ && unzip -o -q kit_epic_entrega.zip && bash ~/kit_epic_entrega/preparar_vm.sh ~/competencia_02_crudo.csv.gz gs://NOMBRE_DEL_BUCKET`. Tiene que terminar con **`ulimit OK`**, **`kit verificado (huellas OK)`** y **`bucket OK`**.
2. Lanzar las 10 en cadena: `bash ~/epe/repo/lanzar.sh EPE_pri01_106937 EPE_pri02_388897 EPE_pri03_458239 EPE_pri04_587429 EPE_pri05_312311 EPE_pri06_394507 EPE_pri07_687691 EPE_pri08_207509 EPE_pri09_539351 EPE_pri10_455993`
3. Avance: `bash ~/epe/repo/estado.sh`. En el log tienen que aparecer `EPH: columnas eliminadas: internet`, `EPH: promedio historico _avgh ...`, `EPE: mes a predecir 202108 SIN clase (entrega)` y al final `EPE: pred_entrega_202108.csv con ...`.
4. Si una corrida se corta: lanzarla de nuevo igual (solo las que faltan); retoma la BO desde `BO_log.txt` y no rehace los modelos ya grabados.

## Bucket
Cada 30 minutos se copia el avance a `gs://NOMBRE_DEL_BUCKET/epe/en_curso/`, y al terminar cada corrida se sube `gs://NOMBRE_DEL_BUCKET/epe/<NOMBRE>.tgz`.
