# epic_sin_internet: wf-epic de la cátedra sin `internet`

## Archivos

| Archivo | Para qué sirve |
|---|---|
| `wf-epic.R` | El script. Lee `config-epic.yaml` de la carpeta donde se corre. |
| `configs/agosto/epic_202108_<primigenia>.yaml` | Configuraciones de agosto: las 10 primigenias de la entrega, 128 semillas cada una. |
| `configs/backtest/epic_<mes>_<primigenia>.yaml` | Configuraciones del backtest: 202103 a 202106, 3 primigenias por mes. |

## Cómo correrlo

1. Copiar una de las configuraciones a la carpeta del script con el nombre `config-epic.yaml`.
2. Correr:
   ```
   Rscript wf-epic.R > corrida.log 2>&1
   ```
   El dataset se busca en `../datasets` y los resultados quedan en `../exp/<exp_name>/`.

## Cambios contra el wf-epic original

- **Saca las variables de `variables_eliminadas` del yaml** (acá, `internet`). Lo hace al leer el dataset, antes de data quality y de lags, así que tampoco entran sus lags ni sus deltas.
- **Toma la ruta del dataset del yaml** en lugar de una fija, y no manda notificaciones.
- **Libera memoria en la optimización.** Después de cada modelo hace `rm("modelo"); gc()`. Sin esto la memoria crece y LightGBM se cae (segfault) alrededor de la iteración 6.

## Qué hace

- Calidad de datos (ceros → NA), lags y deltas de 1, 2 y 12 meses. No usa promedio histórico; esa es la diferencia con [epic_sin_internet_avgh](../epic_sin_internet_avgh/).
- Optimización bayesiana por ganancia:
  - 8 puntos iniciales + 10 inteligentes = 18 evaluaciones;
  - 32 árboles y 32 hojas;
  - undersampling 0,10;
  - kmaldicion 3 y ksemillerio 32.
- Modelo final con el mejor punto y **128 semillas**. La predicción es el promedio de las 128.

## Meses

| | Backtest (mes de prueba T) | Agosto |
|---|---|---|
| Optimización: train | 201901…T−4 | 201901–202104 |
| Optimización: valida | T−2 | 202106 |
| Modelo final: train | 201901…T−2 | 201901–202106 |
| Predice | T | 202108 |

**Ganancia máxima en el backtest** (M$, promedio de 3 primigenias):

| Mes | 202103 | 202104 | 202105 | 202106 |
|---|---|---|---|---|
| Ganancia | 380,4 | 560,5 | 290,2 | 498,3 |

## Salida para el ensamble

La corrida escribe `prob_<mes>_por_iter_semilla.txt`, con una columna por semilla y la columna `prob_final_<iter>`, que es el promedio de las 128.

Para el ensamble se guarda como `predicciones/epic_sin_internet/<corrida>/pred_202108.csv`, con las columnas `numero_de_cliente, foto_mes, prob`, donde `prob` es `prob_final_<iter>`.

En agosto, 202108 no tiene clase, así que la ganancia que la corrida informa para ese mes (`tb_metricas_last.txt`) no significa nada y no se usa.
