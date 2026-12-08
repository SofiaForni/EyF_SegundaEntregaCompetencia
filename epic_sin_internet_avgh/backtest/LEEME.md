# Kit EPIC + promedio histórico, por meses — wf-epic sin `internet` y con `_avgh`, en 202103, 202104, 202105 y 202106

El mismo `wf_epic.R` de `kit_epic` (wf-epic de la cátedra) con tres cambios, marcados `EPH:`:
- **sin `internet`**: se borra al leer el dataset, antes de data quality y lags (no entran ni sus lags, ni sus deltas, ni su promedio). Lista en `campos_eliminados` del yaml; si un nombre no existe, la corrida se corta;
- **promedio histórico `_avgh`**: en la celda de lags, cada variable que tiene lags suma `<variable>_avgh` = promedio del cliente en todos sus registros hasta el mes actual inclusive (ignora NA). Misma definición que `kit_historia`, sobre los valores crudos (EPIC no rankea). ≈ 150 columnas más;
- **mes de test movible**: con T = mes de test, la BO entrena 201901…T−4 y valida con ganancia en T−2; el final entrena 201901…T−2 y predice T con 128 semillas. Para T = 202106 son exactamente los meses de `EPI_` (solo cambia `internet`).

El resto (data quality, lags y deltas 1/2/12, BO de 18 evaluaciones, 32 árboles y 32 hojas, 128 semillas, undersampling 0,10) es igual a `EPI_`. Primigenias = las de la expo (`expo_<T>_priNN_…`) y `JUN_expo`. Corridas `EPH_`, en `~/eph` de la VM.

| Test T | train BO | valida BO | train final | Corridas |
|---|---|---|---|---|
| 202106 | 201901–202102 | 202104 | 201901–202104 | `EPH_202106_pri01_106937`, `EPH_202106_pri02_388897`, `EPH_202106_pri03_458239` |
| 202105 | 201901–202101 | 202103 | 201901–202103 | `EPH_202105_pri01_106937`, `EPH_202105_pri02_388897`, `EPH_202105_pri03_458239` |
| 202104 | 201901–202012 | 202102 | 201901–202102 | `EPH_202104_pri01_106937`, `EPH_202104_pri02_388897`, `EPH_202104_pri03_458239` |
| 202103 | 201901–202011 | 202101 | 201901–202101 | `EPH_202103_pri01_106937`, `EPH_202103_pri02_388897`, `EPH_202103_pri03_458239` |

**RAM:** `EPI_` llegó a 64–75 GB; con `_avgh` se esperan ≈ 75–90 GB: VM de **128 GB**. **Tiempo:** 3,5–5 h por corrida en 8 vCPU; los meses más tempranos entrenan con menos meses y tardan algo menos.

## Para la IA que ayude a correr esto
- **No modificar** nada en la VM. Este kit se genera con `scripts_locales/armar_kit_epic_hist.py` a partir de `kit_epic/`.
- Si algo falla: no corregir. Mostrar el final de `~/eph/exp/<NOMBRE>/corrida.log`.
- No borrar ni pisar `~/eph/exp/` ni las carpetas de otros kits (`~/epi`, etc.). **Una sola cadena por VM.**

## Pasos
1. Subir `kit_epic_hist.zip` y el dataset al home y: `cd ~ && unzip -o -q kit_epic_hist.zip && bash ~/kit_epic_hist/preparar_vm.sh ~/competencia_02_crudo.csv.gz [gs://NOMBRE_DEL_BUCKET]`. Tiene que terminar con **`ulimit OK`** y **`kit verificado (huellas OK)`** (y **`bucket OK`** si se pasó un bucket).
2. Lanzar **una** cadena por VM (se puede cerrar la ventana). Las 12 en una sola VM son ≈ 2 días; repartidas por mes:
   - test 202106: `bash ~/eph/repo/lanzar.sh EPH_202106_pri01_106937 EPH_202106_pri02_388897 EPH_202106_pri03_458239`
   - test 202105: `bash ~/eph/repo/lanzar.sh EPH_202105_pri01_106937 EPH_202105_pri02_388897 EPH_202105_pri03_458239`
   - test 202104: `bash ~/eph/repo/lanzar.sh EPH_202104_pri01_106937 EPH_202104_pri02_388897 EPH_202104_pri03_458239`
   - test 202103: `bash ~/eph/repo/lanzar.sh EPH_202103_pri01_106937 EPH_202103_pri02_388897 EPH_202103_pri03_458239`
   O todas en una VM: `bash ~/eph/repo/lanzar.sh EPH_202106_pri01_106937 EPH_202106_pri02_388897 EPH_202106_pri03_458239 EPH_202105_pri01_106937 EPH_202105_pri02_388897 EPH_202105_pri03_458239 EPH_202104_pri01_106937 EPH_202104_pri02_388897 EPH_202104_pri03_458239 EPH_202103_pri01_106937 EPH_202103_pri02_388897 EPH_202103_pri03_458239`
3. Avance: `bash ~/eph/repo/estado.sh`. En el log tienen que aparecer `EPH: columnas eliminadas: internet`, `EPH: promedio historico _avgh para ...` y `EPI: filas elegidas | train BO: ...`.
4. Si una corrida se corta: lanzarla de nuevo igual (solo las que faltan). wf-epic retoma la bayesiana desde `BO_log.txt` y no rehace los modelos finales ya grabados.

## Bucket
Opcional. Si `preparar_vm.sh` recibió un bucket:
- **cada 30 minutos** se copia el avance de `~/eph/exp/` a `gs://NOMBRE_DEL_BUCKET/eph/en_curso/` (`subir_avance.sh`, lo arranca `lanzar.sh`);
- **al terminar cada corrida** se sube la carpeta comprimida a `gs://NOMBRE_DEL_BUCKET/eph/<NOMBRE>.tgz`.
Registro de subidas: `~/eph/subidas.log`.

## Comparación (en la Mac)
Bajar cada corrida (alcanza con `pred_test_<T>.csv`, `resultado_primigenia.csv`, `meses.csv`) a `resultados_entrega/resultados_epic_meses/`. `Rscript scripts_locales/mezcla_expo_epic_meses.R` compara, por mes y primigenia, expo sola, EPIC sola y la mezcla por rankings.
