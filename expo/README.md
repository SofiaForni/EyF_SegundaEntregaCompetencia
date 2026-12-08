# expo: pesos exponenciales a favor de los meses viejos

## Archivos

| Archivo | Para qué sirve |
|---|---|
| `BF_jun.R` | El script. Lee `config_nuevo.yaml` de la carpeta donde se corre. |
| `configs/agosto_ejemplo_pri01_parte1.yaml` | Configuración de agosto: primigenia 106937, semillas 1 a 15 de las 60. |
| `configs/expo_<mes de prueba>_<primigenia>.yaml` | Las 12 configuraciones del backtest: 202103–202106 × 3 primigenias. El `exp_name` interno dice `JUN_m*expo...`, que es el nombre con el que se corrieron. |

## Cómo correrlo

1. Copiar una de las configuraciones a la carpeta del script con el nombre `config_nuevo.yaml`.
2. Correr:
   ```
   Rscript BF_jun.R > corrida.log 2>&1
   ```
   El dataset se busca en `../datasets` y los resultados quedan en `../exp/<exp_name>/`.

## Receta

**Datos**
- Sin ranking de variables.
- Se eliminan `cprestamos_personales`, `mprestamos_personales`, `internet`, `tmobile_app` y `cmobile_app_trx`. Está en `entrega.variables_eliminadas`.
- Se agregan lag12 y el promedio histórico de cada cliente (`entrega.historia: true`). En total quedan 1031 columnas.

**Pesos por mes** (`training.peso_vida_media: 6`)
- Cada mes pesa `w = 2^(-i/6)`, con `i` = meses desde el primer mes de train.
- Los pesos se normalizan a media 1. Favorecen a los meses más viejos.
- Se usan en la optimización bayesiana y en el modelo final. Validación y test van sin pesos.

**Optimización bayesiana**
- 12 puntos iniciales, sin iteraciones extra.
- Mide AUC sobre el 30 % al azar.
- Explora `num_iterations`, `num_leaves` y `min_sum_hessian_in_leaf`.
- Undersampling de CONTINUA: 0,10.

## Meses

Con `entrega.meses: "auto"` y F = último `foto_mes` del dataset:

| Etapa | Meses |
|---|---|
| Train | primer_mes…F−4 |
| Test | F−2 |
| Modelo final: train | primer_mes…F−2 |
| Modelo final: predice | F |

**Agosto**
- Va con `modelo_entrega: true` y `solo_entrega: true`: no entrena el modelo de test, solo el de agosto.
- Son 60 semillas por primigenia, repartidas en 4 partes con `semillas_desde` / `semillas_hasta` (1–15, 16–30, 31–45, 46–60).
- Cada parte escribe `pred_entrega_202108.csv`, con `numero_de_cliente, foto_mes, prob_<semilla>…, prob`.

**Backtest**
- Va con `modelo_entrega: false`: la corrida termina después del test.
- Para probar en otro mes se agrega `entrega.ultimo_mes`:

  | `ultimo_mes` | Mes de prueba |
  |---|---|
  | 202107 | 202105 |
  | 202106 | 202104 |
  | 202105 | 202103 |

**Ganancia suavizada máxima en el backtest** (M$, promedio de 3 primigenias):

| Mes | expo | Misma receta sin pesos |
|---|---|---|
| 202103 | 354,4 | 354,9 |
| 202104 | 545,7 | 544,4 |
| 202105 | 281,5 | 277,8 |
| 202106 | 505,7 | 497,9 |

## Salida para el ensamble

Por cada primigenia hay que juntar sus 4 partes en `predicciones/expo/prob_expo60_priNN.csv`, con columnas `numero_de_cliente, prob`. La `prob` es el promedio de las 60 columnas `prob_<semilla>`.

Además, `predicciones/expo/chequeo_por_primigenia.csv` indica cuántas semillas tiene cada primigenia (columnas `pri, semillas`). El ensamble solo usa las que tienen 60.

```r
library(data.table)
partes <- lapply(Sys.glob("exp/FIN_expo60_pri01_*_p*/pred_entrega_202108.csv"), fread)
x <- Reduce(function(a, b) merge(a, b, by = "numero_de_cliente"),
            lapply(partes, function(p) p[, !c("foto_mes", "prob")]))
cols <- grep("^prob_", names(x), value = TRUE)          # 60 semillas
fwrite(x[, .(numero_de_cliente, prob = rowMeans(.SD)), .SDcols = cols], "predicciones/expo/prob_expo60_pri01.csv")
```
