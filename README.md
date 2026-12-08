# DMEyF — Segunda competencia: entrega de agosto 2021 (202108)

**Equipo:** Sofía Forni y María Mercedes Fiora

El objetivo es predecir qué clientes se dan de baja en 202108. La ganancia se calcula así:
- +1.072.500 por cada BAJA+2 marcada;
- −27.500 por cualquier otro cliente marcado.

Los modelos se entrenan con `clase01 = BAJA+1 o BAJA+2`.

## Qué se entregó

El archivo de Kaggle es una **mezcla por rankings, en partes iguales, de tres modelos**, y marca como baja a los **10.000 clientes** de mayor puntaje (6,07 % de los 164.647).

| Modelo | Qué es | Primigenias × semillas finales | Carpeta |
|---|---|---|---|
| **expo** | LightGBM con lag12 y promedio histórico, sin ranking. Pesos exponenciales por mes `w = 2^(-i/6)` (vida media 6 meses), aplicados en la BO y en el entrenamiento final | 10 × 60 | [expo/](expo/) |
| **epic_sin_internet** | wf-epic de la cátedra sin la variable `internet` (ni sus lags ni sus deltas) | 10 × 128 | [epic_sin_internet/](epic_sin_internet/) |
| **epic_sin_internet_avgh** | epic_sin_internet más el promedio histórico `<variable>_avgh` de cada cliente | 10 × 128 | [epic_sin_internet_avgh/](epic_sin_internet_avgh/) |

Cómo se arma la mezcla ([ensamble/entrega_tres_modelos.R](ensamble/entrega_tres_modelos.R)):
1. En cada primigenia, la probabilidad pasa a ranking normalizado (`frank(prob)/n`).
2. Dentro de cada modelo se promedian sus 10 primigenias.
3. El puntaje final es el promedio, en partes iguales, de los tres modelos.
4. Se marcan como baja los 10.000 clientes de puntaje más alto.

Los tres modelos usan las mismas 10 primigenias: 106937, 388897, 458239, 587429, 312311, 394507, 687691, 207509, 539351 y 455993.

### Meses

| | meses |
|---|---|
| optimización bayesiana: entrena | 201901–202104 |
| optimización bayesiana: valida | 202106 |
| modelo final: entrena | 201901–202106 (se saltea 202107, que no tiene clase completa) |
| predice | 202108 |

## Cómo se eligió (prueba en 4 meses)

Cada modelo se corrió también en 4 meses con clase conocida (202103, 202104, 202105 y 202106), con 3 primigenias cada uno y el mismo esquema corrido hacia atrás. Para un mes de prueba T:
- la optimización bayesiana entrena 201901…T−4 y valida en T−2;
- el modelo final entrena 201901…T−2 y predice T.

Con esas predicciones se compararon pesos de mezcla y cantidades de envíos. La ganancia es la real, sin suavizar, a un corte fijo de clientes, que es como puntúa Kaggle.

| Candidata | Ganancia promedio por mes | Suma de 4 meses vs expo sola | Peor 5 % (remuestreo) |
|---|---|---|---|
| **1/3 expo + 1/3 epic_sin_internet + 1/3 epic_sin_internet_avgh, 10.000** | **439,5 M** | **+67,3 M** | **+46,0 M** |
| 0,4 expo + 0,3 epic_sin_internet + 0,3 epic_sin_internet_avgh, 10.000 | 439,2 M | +66,3 M | +44,0 M |
| 0,5 expo + 0,5 epic_sin_internet, 10.000 | 436,7 M | +58,8 M | +35,2 M |
| 0,3 expo + 0,7 epic_sin_internet_avgh, 10.200 | 437,0 M | +60,2 M | +32,8 M |
| expo sola, 10.500 | 422,7 M | — | — |

La columna "Peor 5 %" sale de remuestrear clientes 300 veces por mes.

- La mezcla en tercios le gana a la expo sola en los 4 meses y tiene el mejor peor caso.
- Pesos cercanos a tercios dan prácticamente lo mismo.
- epic_sin_internet y epic_sin_internet_avgh ordenan casi igual (correlación de rankings 0,99). Promediar las dos versiones de EPIC con la expo resulta más estable que usar una sola.
- En los 4 meses, el mejor número fijo de clientes para esta mezcla está entre 9.750 y 10.000.

## Cómo reproducir la entrega

1. **Correr los modelos para 202108.** Instrucciones en cada carpeta:
   - [expo/](expo/)
   - [epic_sin_internet/](epic_sin_internet/)
   - [epic_sin_internet_avgh/agosto/](epic_sin_internet_avgh/agosto/)
2. **Juntar las predicciones de agosto** en `predicciones/`. Esa carpeta no está en el repositorio.
   ```
   predicciones/expo/prob_expo60_priNN.csv              numero_de_cliente, prob (promedio de las 60 semillas)
   predicciones/expo/chequeo_por_primigenia.csv          columnas pri, semillas (se usan las de 60 semillas)
   predicciones/epic_sin_internet/<carpeta por primigenia>/pred_202108.csv   numero_de_cliente, foto_mes, prob
   predicciones/epic_sin_internet_avgh/<carpeta por primigenia>/pred_202108.csv   numero_de_cliente, foto_mes, prob
   ```
3. **Armar el archivo de Kaggle** desde la raíz del repositorio:
   ```
   Rscript ensamble/entrega_tres_modelos.R 10000
   ```
   Escribe `salida/kaggle_expo0.33_sininternet0.33_sininternetavgh0.33_N10000_expo10pri.csv`, con las columnas `numero_de_cliente,Predicted`. Requiere R con `data.table`.

## Estructura

```
expo/                     script de expo (BF_jun.R) y configuraciones (backtest de 4 meses y agosto)
epic_sin_internet/        script de epic_sin_internet (wf-epic.R) y configuraciones (backtest de 4 meses y agosto)
epic_sin_internet_avgh/
  backtest/               kit para correr epic_sin_internet_avgh en 202103-202106
  agosto/                 kit para correr epic_sin_internet_avgh para la entrega (202108, 10 primigenias)
ensamble/                 script que arma el archivo de Kaggle
```
