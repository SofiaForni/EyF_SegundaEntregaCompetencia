# epic_sin_internet_avgh: wf-epic de la cátedra sin `internet` y con promedio histórico

Es el `wf_epic.R` de la cátedra con estos cambios:

- **Sin `internet`.** Se borra al leer el dataset, antes de data quality y de lags, así que no entran ni sus lags, ni sus deltas, ni su promedio. La lista de columnas a borrar está en `campos_eliminados` del yaml. Si un nombre no existe en el dataset, la corrida se corta.
- **Promedio histórico `<variable>_avgh`.** Se calcula para cada variable que tiene lags: es el promedio del cliente en todos sus registros hasta el mes actual inclusive, ignorando NA. Suma unas 150 columnas, para un total de 1211.
- **Mes de prueba movible.** Para un mes de prueba T, la optimización bayesiana entrena 201901…T−4 y valida en T−2. El modelo final entrena 201901…T−2 y predice T.
- **Solo en agosto.** 202108 no tiene clase, así que no se calcula ganancia y la corrida escribe `pred_entrega_202108.csv`.

El resto es igual que en [epic_sin_internet](../epic_sin_internet/):
- lags y deltas 1, 2 y 12;
- optimización bayesiana de 18 evaluaciones;
- 32 árboles y 32 hojas;
- undersampling 0,10;
- 128 semillas finales.

| Carpeta | Qué corre | Corridas |
|---|---|---|
| [backtest/](backtest/) | prueba en 202103, 202104, 202105 y 202106 | `EPH_<mes>_<primigenia>`: 4 meses × 3 primigenias |
| [agosto/](agosto/) | entrega 202108 | `EPE_pri01_106937` … `EPE_pri10_455993` |

Los kits de las dos carpetas están copiados tal cual se corrieron, por eso conservan sus nombres internos:
- las corridas usan los prefijos `EPH_` (backtest) y `EPE_` (agosto);
- los cambios en el código están marcados `EPH:` y `EPE:`;
- las carpetas en la VM son `~/eph` y `~/epe`.

No se renombraron porque `HUELLAS.txt` tiene el sha256 de cada archivo y `preparar_vm.sh` lo verifica antes de correr.

## Cómo correrlo (VM con Linux, R y 128 GB de RAM)

Las instrucciones completas están en el `LEEME.md` de cada carpeta. En resumen, para agosto:

1. Copiar la carpeta `agosto/` a la VM y preparar la máquina:
   ```
   bash agosto/preparar_vm.sh ~/competencia_02_crudo.csv.gz [gs://NOMBRE_DEL_BUCKET]
   ```
   El bucket es opcional; si se pasa, el avance se sube cada 30 minutos. Tiene que terminar con `ulimit OK` y `kit verificado (huellas OK)`.
2. Lanzar las 10 primigenias en cadena, una sola cadena por VM:
   ```
   bash ~/epe/repo/lanzar.sh EPE_pri01_106937 EPE_pri02_388897 ... EPE_pri10_455993
   ```
3. Seguir el avance con `bash ~/epe/repo/estado.sh`. Cada corrida tarda unas 4–5 h.
4. Tomar la salida de `~/epe/exp/<corrida>/pred_entrega_202108.csv`; la probabilidad promedio está en la columna `prob`. Para el ensamble va en `predicciones/epic_sin_internet_avgh/<corrida>/pred_202108.csv`, con las columnas `numero_de_cliente, foto_mes, prob`.

**Ganancia máxima en el backtest** (M$, promedio de 3 primigenias):

| Mes | 202103 | 202104 | 202105 | 202106 |
|---|---|---|---|---|
| Ganancia | 389,7 | 564,7 | 294,9 | 505,3 |
