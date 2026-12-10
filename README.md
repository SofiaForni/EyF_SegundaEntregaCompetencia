# DMEyF — Segunda competencia: entrega de agosto 2021 (202108)

**Equipo:** Sofía Forni y María Mercedes Fiora

Los modelos se entrenan con `clase01 = BAJA+1 o BAJA+2`.

El archivo csv es una **mezcla por rankings, en partes iguales, de tres modelos**, y marca como baja a los **10.000 clientes** de mayor puntaje (6,07 % de los 164.647).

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
3. **Armar el archivo de clientes** desde la raíz del repositorio:
   ```
   Rscript ensamble/entrega_tres_modelos.R 10000
   ```

## Estructura

```
expo/                     script de expo (BF_jun.R) y configuraciones (backtest de 4 meses y agosto)
epic_sin_internet/        script de epic_sin_internet (wf-epic.R) y configuraciones (backtest de 4 meses y agosto)
epic_sin_internet_avgh/
  backtest/               kit para correr epic_sin_internet_avgh en 202103-202106
  agosto/                 kit para correr epic_sin_internet_avgh para la entrega (202108, 10 primigenias)
ensamble/                 script que arma el archivo de clientes
```
