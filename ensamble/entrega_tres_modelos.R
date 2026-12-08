# Entrega 202108: mezcla por rankings de expo + epic_sin_internet + epic_sin_internet_avgh (este ultimo con promedio historico).
# Uso (desde la raiz del repositorio):
#   Rscript ensamble/entrega_tres_modelos.R <envios> [w_expo w_sin_internet w_sin_internet_avgh] [primigenias_expo]
#     envios             : clientes que se marcan como baja (la entrega usa 10000)
#     w_expo w_sin_internet w_sin_internet_avgh : pesos (se normalizan a suma 1). Por defecto 1 1 1 = tercios (la entrega).
#     primigenias_expo   : "completas" (por defecto: solo las de 60 semillas, segun chequeo_por_primigenia.csv) o "todas"
# Lee (las predicciones no estan en el repositorio, ver README.md):
#   predicciones/expo/prob_expo60_priNN.csv (+ chequeo_por_primigenia.csv)
#   predicciones/epic_sin_internet/<carpeta de cada primigenia>/pred_202108.csv
#   predicciones/epic_sin_internet_avgh/<carpeta de cada primigenia>/pred_202108.csv
# Metodo: cada primigenia -> ranking normalizado (frank(prob)/n); promedio de las primigenias dentro de cada modelo;
# score = suma de pesos x ranking del modelo; los <envios> clientes de score mas alto = 1.
# Escribe salida/kaggle_expo<w>_sininternet<w>_sininternetavgh<w>_N<envios>_expo<k>pri.csv (numero_de_cliente, Predicted).
suppressPackageStartupMessages(library(data.table))
a <- commandArgs(trailingOnly = TRUE)
N <- if (length(a) >= 1) as.integer(a[1]) else 10000L
W <- if (length(a) >= 4) as.numeric(a[2:4]) else c(1, 1, 1)
PRI_EXPO <- if (length(a) >= 5) a[5] else "completas"
stopifnot(!is.na(N), N > 0, length(W) == 3, all(W >= 0), sum(W) > 0, PRI_EXPO %in% c("completas", "todas"))
W <- W / sum(W); names(W) <- c("expo", "epic_sin_internet", "epic_sin_internet_avgh")
P <- "predicciones"; MES <- 202108
OUT <- "salida"; dir.create(OUT, showWarnings = FALSE, recursive = TRUE)

leer <- function(f) {
  x <- fread(f); stopifnot(all(c("numero_de_cliente", "prob") %in% names(x)), !anyNA(x$prob), !anyDuplicated(x$numero_de_cliente))
  if ("foto_mes" %in% names(x)) stopifnot(all(x$foto_mes == MES))
  setkey(x, numero_de_cliente); x[, .(numero_de_cliente, prob)]
}
expo_dir <- file.path(P, "expo")
fe <- sort(Sys.glob(file.path(expo_dir, "prob_expo60_pri*.csv")))
if (PRI_EXPO == "completas") {
  ch <- fread(file.path(expo_dir, "chequeo_por_primigenia.csv"))
  ok <- ch[semillas == 60, pri]
  fe <- fe[sub("^prob_expo60_(pri[0-9]+)\\.csv$", "\\1", basename(fe)) %in% ok]
}
fv <- sort(Sys.glob(file.path(P, "epic_sin_internet", "*", "pred_202108.csv")))
fh <- sort(Sys.glob(file.path(P, "epic_sin_internet_avgh", "*", "pred_202108.csv")))
fs <- list(expo = fe, epic_sin_internet = fv, epic_sin_internet_avgh = fh)
for (m in names(fs)) { if (W[m] > 0 && length(fs[[m]]) == 0) stop("no hay predicciones de ", m); cat(sprintf("%-22s %2d primigenias | peso %.3f\n", m, length(fs[[m]]), W[m])) }

ids <- NULL; rk <- list()
for (m in names(fs)) if (W[m] > 0) {
  xs <- lapply(fs[[m]], leer)
  if (is.null(ids)) ids <- xs[[1]]$numero_de_cliente
  for (x in xs) stopifnot(identical(x$numero_de_cliente, ids))
  rk[[m]] <- Reduce(`+`, lapply(xs, function(x) frank(x$prob, ties.method = "average") / nrow(x))) / length(xs)
}
if (length(rk) > 1) { cm <- combn(names(rk), 2); for (j in seq_len(ncol(cm))) cat(sprintf("correlacion de rankings %s-%s: %.3f\n", cm[1,j], cm[2,j], cor(rk[[cm[1,j]]], rk[[cm[2,j]]]))) }
score <- Reduce(`+`, Map(function(m) W[m] * rk[[m]], names(rk)))
stopifnot(N <= length(ids))
sal <- data.table(numero_de_cliente = ids, Predicted = as.integer(frank(-score, ties.method = "first") <= N))
stopifnot(sum(sal$Predicted) == N)
f <- file.path(OUT, sprintf("kaggle_expo%.2f_sininternet%.2f_sininternetavgh%.2f_N%d_expo%dpri.csv", W[1], W[2], W[3], N, length(fs$expo)))
fwrite(sal, f)
cat(sprintf("%d clientes | %d marcados como baja (%.2f %%) | %s\n", length(ids), N, 100 * N / length(ids), f))
