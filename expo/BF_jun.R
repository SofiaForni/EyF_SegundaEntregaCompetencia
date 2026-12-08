# ===== celda 3 =====
# instala solo lo que falta (la primera vez puede tardar)
paquetes <- c("data.table", "R.utils", "rlist", "rlang", "ulimit", "primes", "bbotk", "mlr3", "mlr3mbo", "mlr3learners", "DiceKriging", "lightgbm")
faltan <- paquetes[!sapply(paquetes, requireNamespace, quietly = TRUE)]
if (length(faltan) > 0) install.packages(faltan)

# ===== celda 4 =====
# limpio la memoria
rm(list = ls(all.names = TRUE)) # remove all objects
gc(full = TRUE, verbose = FALSE) # garbage collection

library(data.table)
library(R.utils)
library(rlist)
library(rlang)
library(ulimit)
library(primes)
library(bbotk)
library(mlr3)
library(mlr3mbo)
library(mlr3learners)
# library(paradox)
library(DiceKriging)
library(lightgbm)

RNGkind("L'Ecuyer-CMRG") # generador de la plantilla, fijo para todo el script
options(scipen = 999)

# ===== celda 5 =====
if( !exists("envg") ) envg <- env()  # global environment 
envg$interrupcion <- FALSE

# ===== celda 6 =====
# Inteligencia atrapar  Aborts

options(
interrupt = function() {
  cat( "interrupcion")
  envg$interrupcion <- TRUE
  cat( "\n",
   file = "z-Rinterrupt.txt",
   append = TRUE
  )
},

error = function() {
  traceback(20)
  options(error = NULL)

  cat( "\n",
   file = "z-Roptionerror.txt",
   append = TRUE
  )
  
  if( envg$interrupcion == FALSE )
  {
    t <- format(Sys.time(), "%Y%m%d %H%M%S")
    cat( t, "\n",
      file = "z-Rabort.txt",
      append = TRUE
    )

    arch <- "z-Rcanresume.txt"
    if( file.exists( arch ) )  file.remove( arch )
  }

  #stop("exiting after script error")
}
)

# ===== celda 7 =====
notificar <- function( mensaje ) invisible(NULL)   # JUN: sin avisos a servicios externos

# ===== celda 8 =====
# Limitar la memoria RAM
# para detectar con claridad cuando se cae el programa por RAM insuficiwente

action_abortar <- function( mensaje ){

  t0 <- format(Sys.time(), "%Y%m%d %H%M%S")
  cat( t0, "\n",
       file = "z-Rabort.txt",
       append = TRUE
  )

  arch <- "z-Rcanresume.txt"
  if( file.exists( arch ) )  file.remove( arch )

  stop( paste0("Abortando, " , mensaje ) )
}

action_limitar_memoria <- function( GB_min = 4 ) {

  MemTotal <- as.numeric(system("awk '/MemTotal/ {print $2}' /proc/meminfo", intern=TRUE))
  MemTotal <- as.integer( MemTotal/ 1024 - GB_min*1024 )
  if( MemTotal < 0 )  action_abortar( " No hay suficiente RAM para trabajar (min 4GB ) " )
  ulimit::memory_limit( MemTotal )
}

action_limitar_memoria( 4 )  # 4 GB para el OS

# ===== celda 9 =====
t_inicio_total <- Sys.time()
tiempos <- list()
marcar_tiempo <- function(etapa, t_desde) {
  dt <- as.numeric(difftime(Sys.time(), t_desde, units = "mins"))
  tiempos[[etapa]] <<- dt
  cat(sprintf("[tiempo] %s: %.1f min\n", etapa, dt))
  invisible(Sys.time())
}


# ===== celda 10 =====
bitacora <- function( st, arch= "bitacora.txt", verbose= TRUE ) {
  t0 <- Sys.time()
  MemLibre <- as.numeric(system("awk '/MemFree/ {print $2}' /proc/meminfo", intern=TRUE)) / (1024*1024)
  
  if (!file.exists(arch))  {
    # Escribo los titulos
    linea <- "fecha\tmemLibre\tmensaje\n"
    cat(linea, file= arch)
  }

  # escribo el registro
  linea <- paste0(
    format(t0, "%Y%m%d.%H%M%S"), "\t",     # la fecha y hora
    round(MemLibre,1), "\t",
    st, "\n")

  cat(linea, file= arch, append= TRUE)  # grabo al archivo

  if (verbose) cat(linea)   # imprimo por pantalla
}

# ===== celda 13 =====
# Leer el archivo de configuración.
config <- yaml::read_yaml("config_nuevo.yaml",  eval.expr = TRUE)

# ===== celda 14 =====
PARAM <- list()
#directorios
# PARAM$data_dir <- config$directorios$datasets
# PARAM$exp_dir  <- config$directorios$exp

# LEEMOS DIRECCIONES RELATIVAS Y HACEMOS ABOLUTAS PARA EVITAR PROBLEMAS CON LOS "setwd()" en adelante.
PARAM$data_dir <- normalizePath(
  config$directorios$datasets, mustWork = TRUE
)
PARAM$exp_dir <- normalizePath(
  config$directorios$exp, mustWork = TRUE
)

# training y future
PARAM$semillas <- config$training$semillas
PARAM$semilla_primigenia <- config$training$semilla_primigenia
PARAM$training_pct <- config$training$training_pct
PARAM$train <- config$training$train
PARAM$validate <- config$training$validate
PARAM$train_final <- config$training$train_final
PARAM$future <-  config$training$future
# ENTREGA: modo de meses ("auto" = se derivan del dataset en la celda 30; "manual" = las listas del config)
PARAM$meses_modo <- config$entrega$meses
PARAM$primer_mes <- config$entrega$primer_mes
PARAM$train_entrega <- config$training$train_entrega
PARAM$future_entrega <- config$training$future_entrega
stopifnot(PARAM$meses_modo %in% c("auto", "manual"))
# ENTREGA: seleccion de variables por canaritos (archivo del kit_canaritos, columna "variable").
# Vacio = se usan todas. Se lee aca porque todavia estamos en la carpeta del repo (la celda 30 hace setwd).
PARAM$variables_seleccionadas <- character(0)
arch_sel <- config$entrega$variables_seleccionadas
if (!is.null(arch_sel) && nzchar(arch_sel)) {
  if (!file.exists(arch_sel)) stop("no existe el archivo de variables seleccionadas: ", arch_sel)
  PARAM$variables_seleccionadas <- data.table::fread(arch_sel)$variable
  stopifnot(length(PARAM$variables_seleccionadas) > 0)
  cat("Seleccion por canaritos:", length(PARAM$variables_seleccionadas), "variables de", arch_sel, "\n")
}
PARAM$cortes <- config$training$cortes
# JUN: opciones de la prueba
OPC <- list(ranking = config$entrega$ranking, historia = config$entrega$historia,
            vida_media = config$training$peso_vida_media, rare = identical(config$bayesian$metodo, "rare"))
stopifnot(is.logical(OPC$ranking), is.logical(OPC$historia), is.numeric(OPC$vida_media), config$bayesian$metodo %in% c("ent", "rare"))
cat("OPCIONES: ranking", OPC$ranking, "| historia", OPC$historia, "| vida media pesos", OPC$vida_media, "| metodo", config$bayesian$metodo, "\n")
PARAM$trainingstrategy$undersampling <- config$training$undersampling

# diapositiva: ksemillerio 1, repe 1, iteraciones 10
PARAM$hyperparametertuning$kmaldicion <- config$bayesian$kmaldicion      # se va a quedar con el menor
PARAM$hyperparametertuning$ksemillerio <- config$bayesian$ksemillerio    # con 1 y 1 hay una sola particion y una sola semilla en la busqueda
PARAM$hyperparametertuning$repe <- config$bayesian$repe
PARAM$hyperparametertuning$iteraciones <-config$bayesian$iteraciones      # iteraciones bayesianas
PARAM$hyperparametertuning$init <- config$bayesian$init                   # diseno inicial de mlr3mbo (4 x 3 hiperparametros), no cuenta como iteracion

PARAM$notify <- config$notify

# ===== celda 15 =====
PARAM

# ===== celda 16 =====
# chequeamos q existan directorios
if (!dir.exists(PARAM$data_dir)) {
  stop("No existe el directorio de datasets: ", PARAM$data_dir)
}

if (!dir.exists(PARAM$exp_dir)) {
  stop("No existe el directorio de experimentos: ", PARAM$exp_dir)
}

# ===== celda 18 =====
PARAM$experimento <-config$bayesian$exp_name

# ===== celda 19 =====
# diapositiva: produccion con 10 semillas
PARAM$semillas_finales_n <- config$training$semillas_finales  

# ===== celda 20 =====
# Parametros LightGBM

# parametros fijos del LightGBM que se pisaran con la parte variable de la BO
PARAM$lgbm$param_fijos <- config$lgbm$fijos

# ===== celda 22 =====
# # Aqui se cargan los bordes de los hiperparametros de la BO

# # SEGUN BASELINE
# PARAM$hypeparametertuning$hs <- ps(
#   num_iterations = p_int(lower = 64L, upper = 4096L),
#   num_leaves = p_int(lower = 16L, upper = 2048L),
#   min_sum_hessian_in_leaf = p_dbl(lower = 1e-06, upper = 0.1)
# )
# PARAM$hypeparametertuning$hs

# ===== celda 23 =====
# Aqui se cargan los bordes de los hiperparametros de la BO

# Construir el espacio usando todas las entradas de bayesian$hs.
PARAM$hypeparametertuning$hs <- do.call(
  paradox::ps,
  config$lgbm$hs
)
# PARAM$hypeparametertuning$hs2 

# ===== celda 24 =====
# particionar agrega una columna llamada fold a un dataset
#   que consiste en una particion estratificada segun agrupa
# particionar( data=dataset, division=c(70,30),
#  agrupa=clase_ternaria, seed=semilla)   crea una particion 70, 30

particionar <- function(data, division, agrupa = "", campo = "fold", start = 1, seed = NA) {
  if (!is.na(seed)) set.seed(seed, "L'Ecuyer-CMRG")

  bloque <- unlist(mapply(
    function(x, y) {rep(y, x)}, division, seq(from = start, length.out = length(division))))

  data[, (campo) := sample(rep(bloque, ceiling(.N / length(bloque))))[1:.N], by = agrupa]
}

# ===== celda 25 =====
# logueo al archivo BO_log.txt
loguear <- function(preg, arch = NA, verbose = TRUE)
{
  t0 <- Sys.time()
  reg <- copy(preg)
  if ("feature_contri" %in% names(reg)) {
    reg$feature_contri <- reg$feature_contri[1]
  }
  archivo <- arch
  if (is.na(arch)) archivo <- paste0(folder, substitute(reg), ext)


  if (!file.exists(archivo))
  {
    # Escribo los titulos
    linea <- paste0("fecha\t",
                    paste(list.names(reg), collapse = "\t"), "\n")

    cat(linea, file = archivo)
  }

  # escribo el registro
  linea <- paste0(format(t0, "%Y%m%d.%H%M%S"), "\t",     # la fecha y hora
                  gsub(", ", "\t", toString(reg)), "\n")

  cat(linea, file = archivo, append = TRUE)  # grabo al archivo

  if (verbose) cat(linea)   # imprimo por pantalla
}

# ===== celda 27 =====
# PARAM$data_dir <- "~/buckets/b1/datasets"  # gustavo
archivo_crudo    <- file.path(PARAM$data_dir, "competencia_02_crudo.csv")
archivo_ternaria <- file.path(PARAM$data_dir, "competencia_02.csv")

if (!file.exists(archivo_ternaria)) {
  if (!file.exists(archivo_crudo)) stop("No encuentro ni competencia_02.csv ni competencia_02_crudo.csv en ", PARAM$data_dir)

  dataset <- fread(archivo_crudo)

  # calculo el periodo0 consecutivo
  dsimple <- dataset[, list(
    "pos" = .I,
    numero_de_cliente,
    periodo0 = as.integer(foto_mes / 100) * 12 + foto_mes %% 100)]

  # ordeno
  setorder(dsimple, numero_de_cliente, periodo0)

  # calculo topes
  periodo_ultimo <- dsimple[, max(periodo0)]
  periodo_anteultimo <- periodo_ultimo - 1

  # calculo los leads de orden 1 y 2
  dsimple[, c("periodo1", "periodo2") :=
    shift(periodo0, n = 1:2, fill = NA, type = "lead"), numero_de_cliente]

  # assign most common class values = "CONTINUA"
  dsimple[periodo0 < periodo_anteultimo, clase_ternaria := "CONTINUA"]

  # calculo BAJA+1
  dsimple[periodo0 < periodo_ultimo &
    (is.na(periodo1) | periodo0 + 1 < periodo1),
    clase_ternaria := "BAJA+1"]

  # calculo BAJA+2
  dsimple[periodo0 < periodo_anteultimo & (periodo0 + 1 == periodo1)
    & (is.na(periodo2) | periodo0 + 2 < periodo2),
    clase_ternaria := "BAJA+2"]

  # pego el resultado en el dataset original y grabo
  setorder(dsimple, pos)
  dataset[, clase_ternaria := dsimple$clase_ternaria]
  fwrite(dataset, file = archivo_ternaria, sep = ",")
  rm(dataset, dsimple); gc()
}
cat("Uso:", archivo_ternaria, "\n")


# ===== celda 28 =====
# dataset <- fread(archivo_ternaria, stringsAsFactors = TRUE)
# sort(unique(dataset$foto_mes))

# ===== celda 30 =====
# carpeta de trabajo
dir.create(file.path(PARAM$exp_dir, PARAM$experimento), showWarnings = FALSE, recursive = TRUE)
setwd(file.path(PARAM$exp_dir, PARAM$experimento))

# lectura del dataset
# ENTREGA: se lee hasta el ultimo mes (el de la competencia). Data quality es por mes y los lags miran
# solo hacia atras, asi que agregar meses al final no cambia nada de los meses anteriores.
dataset <- fread(archivo_ternaria, stringsAsFactors = TRUE)
stopifnot("clase_ternaria" %in% colnames(dataset))

# ENTREGA: variables que se sacan del modelo (config entrega.variables_eliminadas). Se borran al leer,
# antes de data quality y de los lags/deltas, asi que tampoco se generan sus _lag1/_lag2/_delta1/_delta2.
vars_fuera <- unlist(config$entrega$variables_eliminadas)
faltan_vars <- setdiff(vars_fuera, colnames(dataset))
if (length(faltan_vars) > 0) stop("variables_eliminadas que no estan en el dataset: ", paste(faltan_vars, collapse = ", "))
if (length(vars_fuera) > 0) dataset[, (vars_fuera) := NULL]
cat("Variables eliminadas:", if (length(vars_fuera)) paste(vars_fuera, collapse = ", ") else "ninguna", "\n")
fwrite(data.table(variable = vars_fuera), "variables_eliminadas.csv")

# ENTREGA: meses. Con F = ultimo foto_mes del dataset (sin clase):
#   test (curva local)  = F-2, entrenado con primer_mes .. F-4 (se saltea F-3)
#   entrega (Kaggle)    = F,   entrenado con primer_mes .. F-2 (se saltea F-1, clase incompleta)
mes_a_per <- function(m) as.integer(m %/% 100) * 12L + as.integer(m %% 100) - 1L
per_a_mes <- function(p) as.integer((p %/% 12) * 100 + p %% 12 + 1)
meses_hasta <- function(desde, hasta) per_a_mes(seq(mes_a_per(desde), mes_a_per(hasta)))
# JUN2: opcion entrega.ultimo_mes = se corta el dataset en ese mes (para testear en otro mes, ej. 202107 -> test 202105)
if (!is.null(config$entrega$ultimo_mes)) { dataset <- dataset[foto_mes <= config$entrega$ultimo_mes]; cat("Dataset cortado en", config$entrega$ultimo_mes, "\n") }
mes_F <- max(dataset$foto_mes)
if (PARAM$meses_modo == "auto") {
  pF <- mes_a_per(mes_F)
  PARAM$future         <- per_a_mes(pF - 2L)
  PARAM$train          <- meses_hasta(PARAM$primer_mes, per_a_mes(pF - 4L))
  PARAM$train_entrega  <- meses_hasta(PARAM$primer_mes, per_a_mes(pF - 2L))
  PARAM$future_entrega <- mes_F
}
PARAM$validate <- max(PARAM$train)
PARAM$train_final <- PARAM$train
meses_presentes <- sort(unique(dataset$foto_mes))
stopifnot(all(c(PARAM$train, PARAM$future, PARAM$train_entrega, PARAM$future_entrega) %in% meses_presentes))
stopifnot(max(PARAM$train) < min(PARAM$future), max(PARAM$train_entrega) < min(PARAM$future_entrega))
# el test tiene que tener BAJA+2 (si no, no hay curva) y el mes de entrega no puede tener clase BAJA+2
if (dataset[foto_mes %in% PARAM$future & clase_ternaria == "BAJA+2", .N] == 0) stop("el mes de test ", PARAM$future, " no tiene BAJA+2")
if (dataset[foto_mes %in% PARAM$train_entrega & is.na(clase_ternaria), .N] > 0) stop("hay filas sin clase en los meses de train_entrega")
if (dataset[foto_mes %in% PARAM$future_entrega & clase_ternaria == "BAJA+2", .N] > 0) stop("el mes de entrega ", PARAM$future_entrega, " tiene BAJA+2: no es el mes de la competencia")
meses_tb <- data.table(
  rol = c("train (BO y modelo test)", "test (curva local)", "train_entrega", "entrega (Kaggle)", "ultimo mes del dataset", "modo"),
  meses = c(paste(range(PARAM$train), collapse = "-"), paste(PARAM$future, collapse = " "),
            paste(range(PARAM$train_entrega), collapse = "-"), paste(PARAM$future_entrega, collapse = " "),
            mes_F, PARAM$meses_modo),
  n_meses = c(length(PARAM$train), length(PARAM$future), length(PARAM$train_entrega), length(PARAM$future_entrega), 1L, NA)
)
print(meses_tb)
fwrite(meses_tb, "meses.csv")
# RARE: meses de la BO. Valida en max(train) (F-4) y entrena hasta dos meses antes (F-6), salteando F-5,
# igual que el modelo test (train..F-4, saltea F-3, predice F-2). F-5 y F-4 no entran al training de la BO.
PARAM$validate_BO <- max(PARAM$train)
PARAM$train_BO <- PARAM$train[mes_a_per(PARAM$train) <= mes_a_per(PARAM$validate_BO) - 2L]
stopifnot(length(PARAM$train_BO) > 0, max(PARAM$train_BO) < PARAM$validate_BO)
meses_tb <- rbind(meses_tb, data.table(
  rol = c("train BO (rare)", "validacion BO (rare)"),
  meses = c(paste(range(PARAM$train_BO), collapse = "-"), as.character(PARAM$validate_BO)),
  n_meses = c(length(PARAM$train_BO), 1L)))
print(meses_tb)
fwrite(meses_tb, "meses.csv")
dataset <- dataset[foto_mes <= max(PARAM$future_entrega)]
setorder(dataset, numero_de_cliente, foto_mes)
cat("Meses:", paste(sort(unique(dataset$foto_mes)), collapse = ", "), "|", nrow(dataset), "filas x", ncol(dataset), "columnas\n")
bitacora("Dataset lectura")

# ===== celda 32 =====
# campos_excluidos <- c("numero_de_cliente", "foto_mes", "clase_ternaria")
campos_excluidos <- config$training$campos_excluidos
campos_dq <- setdiff(colnames(dataset), campos_excluidos)
campos_dq <- campos_dq[sapply(dataset[, ..campos_dq], is.numeric)]

correcciones <- list()
for (mes in sort(unique(dataset$foto_mes))) {
  filas <- which(dataset$foto_mes == mes)
  for (campo in campos_dq) {
    x <- dataset[[campo]][filas]
    if (!anyNA(x) && all(x == 0)) {
      set(dataset, i = filas, j = campo, value = NA)
      correcciones[[length(correcciones) + 1]] <- data.table(foto_mes = mes, variable = campo, filas = length(filas))
    }
  }
}
correcciones <- rbindlist(correcciones)
cat("Variables pasadas a NA por mes:", nrow(correcciones), "\n")
if (nrow(correcciones) > 0) {
  print(correcciones)
  fwrite(correcciones, "data_quality_correcciones.csv")
}

bitacora("Data Quality")

# ===== celda 33 =====
getwd()

# ===== celda 34 =====
if (OPC$ranking) {
# ENTREGA: ranking con cero fijo dentro de cada foto_mes, ANTES de los lags y deltas.
# Cada variable numerica (salvo numero_de_cliente, foto_mes y la clase) se REEMPLAZA por su ranking, con el mismo nombre:
#   0 -> 0 | positivos -> rank / cantidad de positivos, en (0, 1] | negativos -> -rank(-x) / cantidad de negativos, en [-1, 0)
#   NA -> NA (incluye lo que data quality paso a NA) | empates: rank promedio
# Despues la celda 35 calcula lags y deltas sobre estos rankings (los deltas quedan en [-2, 2]).
bitacora("Ranking cero fijo START")
rank_cero_fijo <- function(x) {
  out <- rep(NA_real_, length(x))
  ok <- !is.na(x)
  out[ok & x == 0] <- 0
  pos <- which(ok & x > 0)
  if (length(pos) > 0) out[pos] <- frank(x[pos], ties.method = "average") / length(pos)
  neg <- which(ok & x < 0)
  if (length(neg) > 0) out[neg] <- -frank(-x[neg], ties.method = "average") / length(neg)
  out
}

campos_rank <- setdiff(colnames(dataset), campos_excluidos)
campos_rank <- campos_rank[sapply(dataset[, ..campos_rank], is.numeric)]
cat("Ranking cero fijo para", length(campos_rank), "variables\n")
t0 <- Sys.time()
for (campo in campos_rank) {
  set(dataset, j = campo, value = as.numeric(dataset[[campo]]))   # a double (las enteras no admiten el ranking)
  dataset[, (campo) := rank_cero_fijo(get(campo)), by = foto_mes]
}
cat("Listo en", round(as.numeric(Sys.time() - t0, units = "secs"), 1), "seg\n")

# controles: todo en [-1, 1], los NA siguen siendo NA (el ranking no imputa)
rangos_rank <- suppressWarnings(unlist(lapply(campos_rank, function(v) range(dataset[[v]], na.rm = TRUE, finite = TRUE))))
stopifnot(all(rangos_rank[is.finite(rangos_rank)] >= -1 & rangos_rank[is.finite(rangos_rank)] <= 1))
fwrite(data.table(variable = campos_rank), "variables_rankeadas.csv")
bitacora("Ranking cero fijo END")
} else cat("Sin ranking\n")

# ===== celda 35 =====
bitacora("Feature Engineering Historico START")
campos_lag <- setdiff(colnames(dataset), campos_excluidos)
campos_lag <- campos_lag[sapply(dataset[, ..campos_lag], is.numeric)]
cat("Lags y deltas para", length(campos_lag), "variables\n")

t0 <- Sys.time()
dataset[, (paste0(campos_lag, "_lag1")) := shift(.SD, n = 1, fill = NA, type = "lag"), by = numero_de_cliente, .SDcols = campos_lag]
dataset[, (paste0(campos_lag, "_lag2")) := shift(.SD, n = 2, fill = NA, type = "lag"), by = numero_de_cliente, .SDcols = campos_lag]
for (campo in campos_lag) {
  dataset[, paste0(campo, "_delta1") := get(campo) - get(paste0(campo, "_lag1"))]
  dataset[, paste0(campo, "_delta2") := get(campo) - get(paste0(campo, "_lag2"))]
}
cat("Listo en", round(as.numeric(Sys.time() - t0, units = "secs"), 1), "seg |", ncol(dataset), "columnas\n")

bitacora("Feature Engineering Historico END")

# JUN: lag12 y promedio historico (todos los meses del cliente hasta el actual, ignora NA)
if (OPC$historia) {
  invisible(setalloccol(dataset, 2500L))
  dataset[, (paste0(campos_lag, "_lag12")) := shift(.SD, n = 12, fill = NA, type = "lag"), by = numero_de_cliente, .SDcols = campos_lag]
  idx_cliente <- rowid(dataset$numero_de_cliente)
  for (campo in campos_lag) {
    v <- frollmean(as.numeric(dataset[[campo]]), n = idx_cliente, adaptive = TRUE, na.rm = TRUE)
    v[is.nan(v)] <- NA
    set(dataset, j = paste0(campo, "_avgh"), value = v)
  }
  rm(idx_cliente, v)
  cat("Historia (lag12 y promedio) agregada |", ncol(dataset), "columnas\n")
  gc(verbose = FALSE)
}

# ===== celda 37 =====
# clase01: BAJA+1 y BAJA+2 son 1, CONTINUA es 0
dataset[, clase01 := ifelse(clase_ternaria %in% c("BAJA+2", "BAJA+1"), 1L, 0L)]

# stopifnot(identical(sort(PARAM$train), sort(PARAM$train_final)))
dataset_train <- dataset[foto_mes %in% PARAM$train]
dfuture <- dataset[foto_mes %in% PARAM$future]   # datos del futuro, para aplicar el modelo
# ENTREGA: meses que se suman al train para el modelo de entrega (F-3 y F-2) y el mes de la competencia.
# Se separan aca porque despues se borra dataset. No consumen azar: la BO y el modelo test no cambian por agregar el modelo de entrega.
dataset_extra_entrega <- dataset[foto_mes %in% setdiff(PARAM$train_entrega, PARAM$train)]
dfuture_entrega <- dataset[foto_mes %in% PARAM$future_entrega]
stopifnot(nrow(dfuture_entrega) > 0)
rm(dataset); gc(full = TRUE, verbose = FALSE)

dataset_train[, .N, list(foto_mes, clase_ternaria)]

# ===== celda 38 =====
particionar(dataset_train,
  division = c(PARAM$training_pct, 100L - PARAM$training_pct),
  agrupa = "clase_ternaria",
  seed = PARAM$semilla_primigenia # aqui se usa SU semilla
)

# ===== celda 39 =====
# defino los datos que forma parte del training
# aqui se hace el undersampling de los CONTINUA
# notar que para esto utilizo la SEGUNDA semilla

set.seed(PARAM$semilla_primigenia, kind = "L'Ecuyer-CMRG")
dataset_train[, azar := runif(nrow(dataset_train))]
dataset_train[, training := 0L]

dataset_train[
  foto_mes %in% (if (OPC$rare) PARAM$train_BO else PARAM$train) & fold == 1 &   # RARE: solo hasta F-6 (como rare, fold 1 = 70 %)
    (azar <= PARAM$trainingstrategy$undersampling | clase_ternaria %in% c("BAJA+1", "BAJA+2")),
  training := 1L
]

# ===== celda 40 =====
# los campos que se van a utilizar

campos_buenos <- setdiff(
  colnames(dataset_train),
  c("clase_ternaria", "clase01", "fold", "azar", "training")
)
# ENTREGA: si hay seleccion por canaritos, solo esas columnas (numero_de_cliente y foto_mes quedan siempre)
if (length(PARAM$variables_seleccionadas) > 0) {
  faltan_sel <- setdiff(PARAM$variables_seleccionadas, campos_buenos)
  if (length(faltan_sel) > 0) stop("variables seleccionadas que no estan en el dataset (cambio el feature engineering?): ",
                                   paste(head(faltan_sel, 10), collapse = ", "))
  campos_buenos <- intersect(campos_buenos, union(PARAM$variables_seleccionadas, c("numero_de_cliente", "foto_mes")))
}
fwrite(data.table(variable = campos_buenos), "campos_modelo.csv")
cat("Columnas para entrenar:", length(campos_buenos), "(la diapositiva dice 762)\n")

# ===== celda 41 =====
# RARE: la validacion de la BO es el mes validate_BO y se arma en la celda 49

# ===== celda 42 =====
bitacora("Training meses")

# ===== celda 44 =====
# Cada corrida de la BO arranca con un log limpio:
# si ya existe BO_log.txt, se archiva con fecha y hora en el nombre
giter <- 0

if (file.exists("BO_log.txt")) {
  archivo_viejo <- paste0("BO_log_", format(Sys.time(), "%Y%m%d_%H%M%S"), ".txt")
  file.rename("BO_log.txt", archivo_viejo)
  cat("BO_log.txt anterior archivado como", archivo_viejo, "\n")
}

# ===== celda 45 =====
# genero numeros primos
primos <- generate_primes(min = 100000, max = 1000000)

set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")  # inicializo con mi primer semilla

# me quedo con por ejemplo 50 primos al azar
sem_qty <- PARAM$hyperparametertuning$kmaldicion * PARAM$hyperparametertuning$ksemillerio
PARAM$semillas_BO <- sample(primos, sem_qty)
PARAM$semillas_BO
bitacora("Bayesian Optimization semillas")

# ===== celda 46 =====
# En el argumento x llegan los parametros de la bayesiana

Estimar_lightgbm_one <- function(xs, subiter, semillas_local) {

  # x pisa (o agrega) a param_fijos
  param_completo <- modifyList(PARAM$lgbm$param_fijos, xs)
  xx <- copy(param_completo)

  tb_pred <- copy( dvalidate[, list( "clase01"= as.numeric(clase01), gan )])   # RARE: gan
  tb_pred[, prob:= 0.0 ]
  
  kpi <- list()
  kpi$arb_real <- c()
  kpi$hojas_total <- c()
  kpi$vhojas <- list()

  for( isem in seq_along(semillas_local)) {
    
    sem <- semillas_local[isem]
    param_completo$seed <- sem
    # entreno LightGBM
    modelo <- lgb.train(
      data= dtrain,
      param= param_completo
    )

    # Topologia del arbol
    lgb.save( modelo, file= "modelito.txt")
    kpi$res <- system( paste0( "grep leaf_value ", "modelito.txt",  " | wc" ), intern=TRUE )
    kpi$res1 <- strsplit( trimws(gsub("\\s+", " ", kpi$res)), " " )
    kpi$arb_real <- c( kpi$arb_real, as.integer( kpi$res1[[1]][1] ) )
    kpi$hojas_total <- c( kpi$hojas_total, as.integer( kpi$res1[[1]][2] ) )
    kpi$res2 <- system( "grep leaf_value modelito.txt | awk '{print NF}' " , intern=TRUE )
    kpi$vhojas[[isem]] <- unlist( as.integer( strsplit( trimws(gsub("\\s+", " ", kpi$res2)), " " ) ))

    # aplico a los datos de validacion
    prediccion <- predict(
      object= modelo,
      newdata= validate_matrix,
      num_iteration= param_completo$num_iterations
    )

    tb_pred[, prob:= prob + prediccion ]  # acumulo semillerio
  }

  # Calculo de AUC del semillerio
  setorder( tb_pred, -prob)
  tb_pred[, pos_acum := cumsum(clase01)]
  area <- tb_pred[ clase01==0, sum(pos_acum)]
  AUC <- (area / tb_pred[ clase01==0, .N ] ) / tb_pred[ clase01==0, max(pos_acum) ] 


  # obtengo la metrica (AUC en validacion)
  xx$columnas <- ncol(dtrain)
  xx$registros <- nrow(dtrain)
  xx$validate <- nrow(validate_matrix)

  xx$ksemillerio <- length( semillas_local )
  xx$arbolitos <- mean(kpi$arb_real)
  xx$hojas_min <-  mean(unlist(lapply(kpi$vhojas,min)))
  xx$hojas_mean <- mean(unlist(lapply(kpi$vhojas,mean)))
  xx$hojas_max <- mean(unlist(lapply(kpi$vhojas,max)))
  xx$hojas_total <- sum(kpi$hojas_total)

  # RARE: la metrica es la ganancia (millones) del semillerio en el mes de validacion, suavizada como la curva
  tb_pred[, gan_acum := cumsum(gan)]   # tb_pred ya esta ordenado por -prob
  tb_pred[, gan_suave := frollmean(gan_acum, n = 1001, align = "center", na.rm = TRUE)]
  xx$auc_bo <- AUC
  xx$envios_bo <- tb_pred[, which.max(gan_suave)]

  xx$subiter <- subiter
  xx$iter <- giter
  xx$metrica <- if (OPC$rare) tb_pred[, max(gan_suave, na.rm = TRUE)] else AUC

  return(xx)
}

# ===== celda 47 =====
Estimar_lightgbm <- function(xs) {

  flush.console()
  giter <<- giter + 1

  semillas_local <- PARAM$semillas_BO[ seq(PARAM$hyperparametertuning$ksemillerio) ]
  res1 <- Estimar_lightgbm_one( xs, 1, semillas_local)

  cat( res1$metrica, "\t" )
  if( res1$metrica > GLOBAL_metrica_mayor & 
      PARAM$hyperparametertuning$kmaldicion > 1 ) {
      
    menor <- res1$metrica
    for( i in 2:PARAM$hyperparametertuning$kmaldicion ) {
      
      desde <- PARAM$hyperparametertuning$ksemillerio * (i-1) + 1
      hasta <- desde + PARAM$hyperparametertuning$ksemillerio  - 1
      semillas_local <- PARAM$semillas_BO[ desde:hasta ]
      
      res <- Estimar_lightgbm_one( xs, i, semillas_local)
      cat( res$metrica, "\t" )
      if( res$metrica < menor ) {
          menor <- res$metrica
          res1 <- copy( res )
      }
    }
  }
  cat( "\n" )

  if( res1$metrica  > GLOBAL_metrica_mayor )  GLOBAL_metrica_mayor <<-  res1$metrica

  loguear(res1, "BO_log.txt")
  bitacora(paste0("Bayesian Optimization  iter= ", res1$iter ) )
  set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")  # le reordeno a mlr3MBO
  return( list( metrica = res1$metrica) )
}

# ===== celda 48 =====
# JUN: peso exponencial a favor de los meses VIEJOS, w = 2^(-i / vida_media), i = meses desde el primer mes de train,
# normalizado a media 1. En la BO y en el entrenamiento final; validacion y test sin pesos. vida_media 0 = sin pesos.
peso_mes <- function(fm) {
  if (OPC$vida_media <= 0) return(NULL)
  idx <- function(x) (x %/% 100L) * 12L + x %% 100L
  w <- 2^(-(idx(fm) - idx(min(PARAM$train))) / OPC$vida_media)
  w / mean(w)
}
if (OPC$vida_media > 0) { cat("Pesos por mes (media 1 sobre las filas):\n"); print(data.table(foto_mes = c(201901, 202001, 202104), peso_sin_normalizar = round(2^(-c(0, 12, 27) / OPC$vida_media), 3))) }
# dejo los datos de training en el formato que necesita LightGBM

dtrain <- lgb.Dataset(
  data = data.matrix(dataset_train[training == 1L, campos_buenos, with = FALSE]),
  label = dataset_train[training == 1L, clase01],
  weight = peso_mes(dataset_train[training == 1L, foto_mes]),
  free_raw_data = FALSE
)

nrow(dtrain)
ncol(dtrain)
gc(full= TRUE, verbose= FALSE)
bitacora("dtrain creado")

# ===== celda 49 =====
# JUN: rare valida en un mes entero con ganancia; ent valida en el 30 % (fold 2) con AUC
dvalidate <- if (OPC$rare) dataset_train[foto_mes == PARAM$validate_BO] else dataset_train[fold == 2L]
dvalidate[, gan := ifelse(clase_ternaria == "BAJA+2", 1.0725, -0.0275)]   # millones
validate_matrix <- data.matrix(dvalidate[, campos_buenos, with = FALSE])
cat("Validacion BO:", if (OPC$rare) paste("mes", PARAM$validate_BO) else "30 % de los meses de train", "|", nrow(dvalidate), "filas |",
    dvalidate[clase_ternaria == "BAJA+2", .N], "BAJA+2 | training BO:", dataset_train[training == 1L, .N], "filas\n")
gc(full= TRUE, verbose= FALSE)
bitacora("validate_matrix creada")

# ===== celda 50 =====
t0_bo <- Sys.time()

# Aqui comienza la configuracion de la Bayesian Optimization

# en este archivo quedan la evolucion binaria de la BO
kbayesiana <- "bayesiana.RDATA"

funcion_optimizar <- Estimar_lightgbm # la funcion que voy a maximizar

objective <- ObjectiveRFun$new(
  fun = funcion_optimizar,
  domain = PARAM$hypeparametertuning$hs,
  codomain = ps(metrica = p_dbl(tags = "maximize")),
  id = "BO_lightgbm"
)


# diseno inicial (12) + iteraciones bayesianas (10) = 22 evaluaciones
instance <- OptimInstanceBatchSingleCrit$new(
  objective = objective,
  terminator = trm("evals", n_evals = PARAM$hyperparametertuning$init + PARAM$hyperparametertuning$iteraciones)
)


surrogate <- srlrn(lrn("regr.km",
  optim.method = "BFGS",
  nugget.estim = TRUE,
  control = list(trace = FALSE)))

acq_function <- acqf("ei")                 # expected improvement

acq_optimizer <- acqo(
  optimizer = opt("random_search", batch_size = 1000),
  terminator = trm("evals", n_evals = 1000)
)

optimizer <- opt("mbo",
  loop_function = bayesopt_ego,
  surrogate = surrogate,
  acq_function = acq_function,
  acq_optimizer = acq_optimizer
)

bitacora("Bayesian Optimization configured")

# ===== celda 52 =====
bitacora("Bayesian Optimization START")
GLOBAL_metrica_mayor <- -Inf
bayesiana_salida <- optimizer$optimize(instance)
bitacora("Bayesian Optimization END")

# ===== celda 53 =====
# control: deben ser init + iteraciones evaluaciones (22)
cat("Evaluaciones de la BO:", nrow(instance$archive$data),
    "| esperadas:", PARAM$hyperparametertuning$init + PARAM$hyperparametertuning$iteraciones, "\n")

marcar_tiempo("bayesiana", t0_bo)


# ===== celda 56 =====
# cargo los mejores hiperparametros, que son los de mayor metrica
tb_bayesiana <- fread("BO_log.txt")
# control: el log tiene que tener solo las evaluaciones de esta corrida (init + iteraciones)
stopifnot(nrow(tb_bayesiana) == PARAM$hyperparametertuning$init + PARAM$hyperparametertuning$iteraciones)
setorder(tb_bayesiana, -metrica)
PARAM$out$lgbm$mejores_hiperparametros <- as.list(tb_bayesiana[1])

param_final <- modifyList(PARAM$lgbm$param_fijos,
  PARAM$out$lgbm$mejores_hiperparametros)

# libero la memoria de la BO
rm(dtrain, dvalidate,validate_matrix); gc(full = TRUE, verbose = FALSE)

print(tb_bayesiana[1, list(learning_rate, num_iterations, num_leaves, min_sum_hessian_in_leaf, auc_bo, ganancia_validacion_M = metrica)])
bitacora("Final Training housekeeping")

# ===== celda 58 =====
# genero numeros primos
primos <- generate_primes(min = 100000, max = 1000000)

set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")  # inicializo con mi primer semilla

# me quedo con por ejemplo 50 primos al azar
PARAM$semillas_final <- sample(primos, PARAM$semillas_finales_n)
# AGO3: cada trabajo corre solo una parte de las semillas finales (semillas_desde..semillas_hasta)
if (!is.null(config$training$semillas_desde)) {
  PARAM$semillas_final <- PARAM$semillas_final[config$training$semillas_desde:config$training$semillas_hasta]
  cat("Semillas finales de esta parte:", config$training$semillas_desde, "a", config$training$semillas_hasta, "de", PARAM$semillas_finales_n, "\n")
}
PARAM$semillas_final
bitacora("Final Training semillas")

# AGO3: con entrega.solo_entrega = true se saltea el modelo test (202106) y se entrena solo el de entrega
SOLO_ENTREGA <- isTRUE(config$entrega$solo_entrega)
if (SOLO_ENTREGA) cat("Modelo test OMITIDO (entrega.solo_entrega: true)\n")
if (!SOLO_ENTREGA) {
# ===== celda 60 =====
bitacora("Final Training START")
X_future <- data.matrix(dfuture[, campos_buenos, with = FALSE])
prob_semillas <- matrix(NA_real_, nrow = nrow(X_future), ncol = length(PARAM$semillas_final))

t0_prod <- Sys.time()
lista_importancia <- list()
tiempos_semillas <- list()

set.seed(PARAM$semilla_primigenia, kind= "L'Ecuyer-CMRG")  # inicializo con mi primer semilla
dataset_train[, azar := runif(.N)]
dataset_train_sample <- dataset_train[
  azar <= PARAM$trainingstrategy$undersampling | clase_ternaria %in% c("BAJA+1", "BAJA+2")
]

dtrain_final <- lgb.Dataset(
  data= data.matrix(dataset_train_sample[, campos_buenos, with = FALSE]),
  label= dataset_train_sample[, clase01],
  weight = peso_mes(dataset_train_sample[, foto_mes])
)


for (j in seq_along(PARAM$semillas_final)) {
  sem <- PARAM$semillas_final[j]
  t1 <- Sys.time()

  param_semilla <- param_final
  param_semilla$seed <- sem

  modelo_final <- lgb.train(
    data= dtrain_final,
    param= param_semilla
  )

  # si el modelo es muy grande, lgb.importance supera el limite de texto de R
  imp <- tryCatch(lgb.importance(modelo_final), error = function(e) {
    cat("AVISO importancia no calculada:", conditionMessage(e), "\n")
    data.table(Feature = NA_character_, Gain = NA_real_, Cover = NA_real_, Frequency = NA_real_)
  })
  imp[, semilla := sem]
  lista_importancia[[j]] <- imp


  # aplico el modelo a los datos del futuro
  prob_semillas[, j] <- predict(modelo_final, X_future)
  rm(modelo_final); gc(verbose = FALSE)
  dt_semilla <- round(as.numeric(Sys.time() - t1, units = "mins"), 2)
  tiempos_semillas[[j]] <- data.table(semilla = sem, minutos = dt_semilla)
  cat("Semilla", sem, "lista en", dt_semilla, "min\n")
  bitacora(paste0("Final Training  iter= ", j ) )
}

prob_final <- rowMeans(prob_semillas)
saveRDS(prob_semillas, paste0("prob_", PARAM$future[1], "_por_semilla.rds"))  # ENTREGA: nombre con el mes real

# ENTREGA: predicciones del test con ids y clase, una columna por semilla (para la curva de ganancia local)
pred_test <- dfuture[, list(numero_de_cliente, foto_mes, clase_ternaria)]
pred_test[, paste0("prob_", PARAM$semillas_final) := as.data.table(prob_semillas)]
pred_test[, prob := prob_final]
fwrite(pred_test, paste0("pred_test_", PARAM$future[1], ".csv"))
rm(pred_test)

tb_importancia <- rbindlist(lista_importancia)
tb_importancia_prom <- tb_importancia[, list(
  Gain_prom = mean(Gain), Gain_sd = sd(Gain),
  Cover_prom = mean(Cover), Frequency_prom = mean(Frequency)
), by = Feature]

setorder(tb_importancia_prom, -Gain_prom)
fwrite(tb_importancia, "feature_importance_por_semilla.csv")
fwrite(tb_importancia_prom, "feature_importance_promedio.csv")
fwrite(rbindlist(tiempos_semillas), "tiempos_por_semilla.csv")
marcar_tiempo("produccion_semillerio", t0_prod)
bitacora("Final Training END")

# ===== celda 62 =====
auc_rank <- function(y, p) {
  r <- frank(p, ties.method = "average")
  n1 <- sum(y == 1); n0 <- sum(y == 0)
  (sum(r[y == 1]) - n1 * (n1 + 1) / 2) / (n1 * n0)
}

# ganancia de cada cliente del future (en el orden de dfuture)
gan_cliente <- ifelse(dfuture$clase_ternaria == "BAJA+2", 1072500, -27500)

# ganancia maxima de cada semilla, para ver la variabilidad
gan_max_semilla <- sapply(seq_along(PARAM$semillas_final), function(j) max(cumsum(gan_cliente[order(-prob_semillas[, j])])))

# calculo la ganancia en los datos del futuro para todos los cortes (ensamble de las semillas)
tb_prediccion <- dfuture[, list(numero_de_cliente, foto_mes, clase_ternaria)]
tb_prediccion[, prob := prob_final]
tb_prediccion[, gan := ifelse(clase_ternaria == "BAJA+2", 1072500, -27500)]
auc_test <- auc_rank(dfuture$clase01, prob_final)

setorder(tb_prediccion, -prob)
tb_prediccion[, ganancia_acumulada := cumsum(gan)]
tb_prediccion[, gan_suave := frollmean(ganancia_acumulada, n=1001, align="center", na.rm=TRUE)]
tb_prediccion[, pos := sequence(.N)]

# ganancia_max <- tb_prediccion[, max(ganancia_acumulada)]
ganancia_max <- tb_prediccion[, max(gan_suave, na.rm=TRUE)]
envios_max <- tb_prediccion[which.max(gan_suave), pos]

cat("\n================ BASELINE: train", min(PARAM$train), "-", max(PARAM$train), ", test", PARAM$future, "================\n")
cat("Columnas para entrenar:        ", length(campos_buenos), "\n")
cat("Ganancia validacion BO (M):    ", round(tb_bayesiana[1, metrica], 3), "en", PARAM$validate_BO, "| AUC BO", round(tb_bayesiana[1, auc_bo], 5), "\n")
cat("AUC en 202106 (ensamble):      ", round(auc_test, 5), "(target BAJA+1 y BAJA+2)\n")
cat("Mejores hiperparametros:        learning_rate =", signif(tb_bayesiana[1, learning_rate], 4), "| num_iterations =", tb_bayesiana[1, num_iterations],
    "| num_leaves =", tb_bayesiana[1, num_leaves],
    "| min_sum_hessian_in_leaf =", signif(tb_bayesiana[1, min_sum_hessian_in_leaf], 4), "\n")
cat("GANANCIA MAXIMA SUAVE (ensamble):    ", format(ganancia_max, big.mark = ".", scientific = FALSE), "\n")
cat("CANTIDAD DE ENVIOS (maximo):   ", envios_max, "\n")
cat("Ganancia maxima por semilla:    media", format(round(mean(gan_max_semilla)), big.mark = ".", scientific = FALSE),
    "| desvio", format(round(sd(gan_max_semilla)), big.mark = ".", scientific = FALSE), "\n")

notificar( ganancia_max ) # instalar app  nty en el movil, suscribirse al canal  germancito
bitacora("Final Training Resultados Reportar")

# ===== celda 63 =====
# ganancia en los cortes de la plantilla y en el maximo
envios <- sort(unique(c(PARAM$cortes, envios_max)))
tabla_gan <- data.table(
  envios = envios,
  ganancia = sapply(envios, function(e) tb_prediccion[1:e, sum(gan)])
)
tabla_gan[, ganancia_M := ganancia / 1e6]
tabla_gan[, es_el_maximo := envios == envios_max]
print(tabla_gan)

fwrite(tabla_gan, "ganancia_por_envios.csv")
fwrite(tb_prediccion[, list(pos, prob, gan, ganancia_acumulada)], "curva_ganancia.csv")
fwrite(data.table(
  columnas = length(campos_buenos), auc_validacion_BO = tb_bayesiana[1, auc_bo], ganancia_validacion_BO_M = tb_bayesiana[1, metrica], learning_rate = tb_bayesiana[1, learning_rate], auc_202106 = auc_test,
  num_iterations = tb_bayesiana[1, num_iterations], num_leaves = tb_bayesiana[1, num_leaves],
  min_sum_hessian_in_leaf = tb_bayesiana[1, min_sum_hessian_in_leaf],
  ganancia_maxima = ganancia_max, envios_en_el_maximo = envios_max), "resumen.csv")
cat("\nArchivos guardados en", getwd(), "\n")

marcar_tiempo("TOTAL", t_inicio_total)
tiempos_tb <- data.table(etapa = names(tiempos), minutos = round(unlist(tiempos), 2))
fwrite(tiempos_tb, "tiempos_ejecucion.csv")
print(tiempos_tb)
bitacora("Final Training Resultados Cortes")

# ===== celda 64 =====
plot(tb_prediccion$pos, tb_prediccion$ganancia_acumulada / 1e6, type = "l", lwd = 2, col = "#0F7B6C",
     xlab = "Cantidad de envios", ylab = "Ganancia (millones)", main = "Baseline: curva de ganancia en 202106")
abline(v = envios_max, lty = 2, col = "#D9822B")
legend("bottomright", legend = paste0("maximo: ", round(ganancia_max / 1e6, 1), " M con ", envios_max, " envios"), bty = "n")

# ===== celda 65 =====
# Tabla de referencia: ganancia en cortes FIJOS (ensamble y por semilla) en 202106
cortes_ref <- sort(unique(c(PARAM$cortes, 10600, 12000)))

# ganancia acumulada de cada semilla (filas = ranking, columnas = semillas)
gan_acum_semilla <- sapply(seq_along(PARAM$semillas_final), function(j) {
  cumsum(gan_cliente[order(-prob_semillas[, j])])
})

tabla_ref <- data.table(
  envios            = cortes_ref,
  ensamble_M        = tb_prediccion$ganancia_acumulada[cortes_ref] / 1e6,
  semilla_media_M   = sapply(cortes_ref, function(e) mean(gan_acum_semilla[e, ])) / 1e6,
  semilla_sd_M      = sapply(cortes_ref, function(e) sd(gan_acum_semilla[e, ])) / 1e6,
  semilla_min_M     = sapply(cortes_ref, function(e) min(gan_acum_semilla[e, ])) / 1e6,
  semilla_max_M     = sapply(cortes_ref, function(e) max(gan_acum_semilla[e, ])) / 1e6
)

# rango de envios donde el ensamble queda a menos de 1 desvio por semilla del maximo
sd_ref <- mean(tabla_ref$semilla_sd_M)
max_ens <- max(tb_prediccion$ganancia_acumulada) / 1e6
cat("Maximo del ensamble:", round(max_ens, 2), "M | desvio medio por semilla:", round(sd_ref, 2), "M\n")
cat("Cortes a menos de 1 desvio del maximo:",
    paste(tabla_ref[ensamble_M >= max_ens - sd_ref, envios], collapse = ", "), "\n\n")

print(tabla_ref[, lapply(.SD, round, 2), .SDcols = names(tabla_ref)])
fwrite(tabla_ref, "tabla_referencia_cortes_fijos.csv")

# ===== celda 66 =====
bitacora("Fin")

# ===== celda 67 =====


# ===== celda 69 =====
FORMA <- "por_fila"

# --- resultado de la primigenia en el test (maximo de la ganancia suavizada del ensamble) ---
resultado <- data.table(
  forma = FORMA, p = PARAM$trainingstrategy$undersampling, primigenia = PARAM$semilla_primigenia,
  ganancia_suave_max = ganancia_max, envios_suave_max = envios_max,
  ganancia_cruda_max = max(tb_prediccion$ganancia_acumulada),
  envios_cruda_max = which.max(tb_prediccion$ganancia_acumulada),
  auc_202106 = auc_test,
  bo_mejor_iter = tb_bayesiana[1, iter], auc_validacion_BO = tb_bayesiana[1, auc_bo], ganancia_validacion_BO_M = tb_bayesiana[1, metrica], learning_rate = tb_bayesiana[1, learning_rate],
  num_iterations = tb_bayesiana[1, num_iterations], num_leaves = tb_bayesiana[1, num_leaves],
  min_sum_hessian_in_leaf = tb_bayesiana[1, min_sum_hessian_in_leaf]
)
print(resultado)
fwrite(resultado, "resultado_primigenia.csv")

# --- controles del sorteo final del modelo test (uno solo por primigenia) ---
meses_cont <- dataset_train[clase_ternaria == "CONTINUA", .N, by = numero_de_cliente]
clientes_cortos <- meses_cont[N < length(PARAM$train), numero_de_cliente]
cont <- dataset_train_sample[clase_ternaria == "CONTINUA"]
controles <- data.table(
  forma = FORMA, p = PARAM$trainingstrategy$undersampling, primigenia = PARAM$semilla_primigenia,
  filas_continua = nrow(cont),
  cupo = round(PARAM$trainingstrategy$undersampling * sum(meses_cont$N)),
  filas_bajas = dataset_train_sample[clase_ternaria != "CONTINUA", .N],
  clientes_continua = uniqueN(cont$numero_de_cliente),
  pct_filas_clientes_cortos = round(100 * mean(cont$numero_de_cliente %in% clientes_cortos), 2)
)
print(controles)
fwrite(controles, "controles.csv")

# --- ganancia por semilla (informativa: las 10 semillas comparten la muestra) ---
gan_semilla <- rbindlist(lapply(seq_along(PARAM$semillas_final), function(j) {
  acum <- cumsum(gan_cliente[order(-prob_semillas[, j])])
  data.table(forma = FORMA, p = PARAM$trainingstrategy$undersampling, primigenia = PARAM$semilla_primigenia,
             semilla = PARAM$semillas_final[j], ganancia_maxima = max(acum), envios_en_el_maximo = which.max(acum),
             auc_202106 = auc_rank(dfuture$clase01, prob_semillas[, j]))
}))
print(gan_semilla)
fwrite(gan_semilla, "ganancia_por_semilla.csv")

# --- huellas de la corrida (ids, semillas, puntos de la BO) para controlar reproducibilidad ---
huella <- function(x) { f <- tempfile(); writeLines(sort(as.character(x)), f); h <- unname(tools::md5sum(f)); unlink(f); h }
probar <- function(expr) tryCatch(as.character(expr), error = function(e) paste("ERROR:", conditionMessage(e)))
bo_orden <- fread("BO_log.txt")
setorder(bo_orden, iter)
comparabilidad <- data.table(
  control = c("filas_dataset_train", "validacion_30_ids_clase", "bajas_en_training_BO", "columnas_campos_buenos",
              "semillas_BO", "semillas_finales", "bo_puntos_iniciales", "future_ids_clase", "hiperparametros_fijos",
              "continua_en_training_BO", "continua_en_entrenamiento_final", "bo_mejor_punto"),
  valor = c(
    probar(nrow(dataset_train)),
    probar(huella(dataset_train[fold == 2L, paste(numero_de_cliente, foto_mes, clase_ternaria)])),
    probar(huella(dataset_train[training == 1L & clase_ternaria != "CONTINUA", paste(numero_de_cliente, foto_mes)])),
    probar(huella(campos_buenos)),
    probar(paste(PARAM$semillas_BO, collapse = " ")),
    probar(paste(PARAM$semillas_final, collapse = " ")),
    probar(paste(bo_orden[seq_len(PARAM$hyperparametertuning$init),
                 sprintf("%d/%d/%.6f", as.integer(num_iterations), as.integer(num_leaves), min_sum_hessian_in_leaf)], collapse = " ")),
    probar(huella(dfuture[, paste(numero_de_cliente, foto_mes, clase_ternaria)])),
    probar(huella(paste(names(PARAM$lgbm$param_fijos), unlist(PARAM$lgbm$param_fijos)))),
    probar(dataset_train[training == 1L & clase_ternaria == "CONTINUA", .N]),
    probar(nrow(cont)),
    probar(bo_orden[which.max(metrica), sprintf("%d/%d/%.6f", as.integer(num_iterations), as.integer(num_leaves), min_sum_hessian_in_leaf)])
  ),
  debe_coincidir = c(rep(TRUE, 9), FALSE, FALSE, FALSE)
)
print(comparabilidad)
fwrite(comparabilidad, "comparabilidad.csv")

}  # fin del modelo test (AGO3)

# ===== celda 70 =====
# ENTREGA: modelo para el mes de la competencia (ver PIPELINE.md)
# Mismo criterio que el modelo test, corrido dos meses: train primer_mes .. F-2, se saltea F-1, predice F.
# Mismos hiperparametros (param_final de la BO), misma p, mismas 10 semillas finales y el mismo sorteo
# (set.seed(primigenia) + runif sobre todas las filas del train, en el orden dataset_train y despues los meses nuevos).
# ENTREGA: con entrega.modelo_entrega = false (corridas de validacion) la corrida termina aca.
# Todo lo del modelo test ya quedo guardado (celdas 60-69) y esta celda va despues de todo el azar del test.
if (isFALSE(config$entrega$modelo_entrega)) {
  writeLines("modelo de entrega omitido (entrega.modelo_entrega: false)", "SIN_ENTREGA.txt")
  cat("Entrega OMITIDA (entrega.modelo_entrega: false)\n")
  bitacora("Entrega OMITIDA")
  quit(save = "no", status = 0)
}
bitacora("Entrega START")
t0_ent <- Sys.time()
rm(list = intersect(c("dtrain_final", "dataset_train_sample", "X_future"), ls())); gc(full = TRUE, verbose = FALSE)

set.seed(PARAM$semilla_primigenia, kind = "L'Ecuyer-CMRG")
azar_ent <- runif(nrow(dataset_train) + nrow(dataset_extra_entrega))
dataset_train[, azar := azar_ent[seq_len(.N)]]
dataset_extra_entrega[, azar := azar_ent[nrow(dataset_train) + seq_len(.N)]]
rm(azar_ent)
regla_sorteo <- quote(azar <= PARAM$trainingstrategy$undersampling | clase_ternaria %in% c("BAJA+1", "BAJA+2"))
# se sortea por partes y se juntan solo las filas elegidas (juntar todo el train duplicaria la RAM)
dataset_entrega_sample <- rbindlist(list(
  dataset_train[eval(regla_sorteo), c(campos_buenos, "clase_ternaria", "clase01"), with = FALSE],
  dataset_extra_entrega[eval(regla_sorteo), c(campos_buenos, "clase_ternaria", "clase01"), with = FALSE]
), use.names = TRUE)
stopifnot(setequal(unique(dataset_entrega_sample$foto_mes), PARAM$train_entrega))

controles_entrega <- data.table(
  p = PARAM$trainingstrategy$undersampling, primigenia = PARAM$semilla_primigenia,
  train_desde = min(PARAM$train_entrega), train_hasta = max(PARAM$train_entrega), mes_entrega = PARAM$future_entrega[1],
  filas_continua = dataset_entrega_sample[clase_ternaria == "CONTINUA", .N],
  cupo = round(PARAM$trainingstrategy$undersampling *
                 (dataset_train[clase_ternaria == "CONTINUA", .N] + dataset_extra_entrega[clase_ternaria == "CONTINUA", .N])),
  filas_bajas = dataset_entrega_sample[clase_ternaria != "CONTINUA", .N],
  filas_entrega = nrow(dfuture_entrega)
)
print(controles_entrega)
fwrite(controles_entrega, "controles_entrega.csv")

rm(dataset_train, dataset_extra_entrega); gc(full = TRUE, verbose = FALSE)

dtrain_entrega <- lgb.Dataset(
  data = data.matrix(dataset_entrega_sample[, campos_buenos, with = FALSE]),
  label = dataset_entrega_sample[, clase01],
  weight = peso_mes(dataset_entrega_sample[, foto_mes])   # FIN: mismos pesos que en el test
)
rm(dataset_entrega_sample); gc(full = TRUE, verbose = FALSE)

X_entrega <- data.matrix(dfuture_entrega[, campos_buenos, with = FALSE])
prob_entrega <- matrix(NA_real_, nrow = nrow(X_entrega), ncol = length(PARAM$semillas_final))
tiempos_entrega <- list()

for (j in seq_along(PARAM$semillas_final)) {
  sem <- PARAM$semillas_final[j]
  t1 <- Sys.time()
  param_semilla <- param_final
  param_semilla$seed <- sem
  modelo_entrega <- lgb.train(data = dtrain_entrega, param = param_semilla)
  prob_entrega[, j] <- predict(modelo_entrega, X_entrega)
  rm(modelo_entrega); gc(verbose = FALSE)
  dt_semilla <- round(as.numeric(Sys.time() - t1, units = "mins"), 2)
  tiempos_entrega[[j]] <- data.table(semilla = sem, minutos = dt_semilla)
  cat("Entrega: semilla", sem, "lista en", dt_semilla, "min\n")
  bitacora(paste0("Entrega Training  iter= ", j))
}

saveRDS(prob_entrega, paste0("prob_entrega_", PARAM$future_entrega[1], "_por_semilla.rds"))
pred_entrega <- dfuture_entrega[, list(numero_de_cliente, foto_mes)]
pred_entrega[, paste0("prob_", PARAM$semillas_final) := as.data.table(prob_entrega)]
pred_entrega[, prob := rowMeans(prob_entrega)]
fwrite(pred_entrega, paste0("pred_entrega_", PARAM$future_entrega[1], ".csv"))
fwrite(rbindlist(tiempos_entrega), "tiempos_por_semilla_entrega.csv")

marcar_tiempo("entrega_semillerio", t0_ent)
marcar_tiempo("TOTAL_con_entrega", t_inicio_total)
fwrite(data.table(etapa = names(tiempos), minutos = round(unlist(tiempos), 2)), "tiempos_ejecucion.csv")
cat("Entrega lista:", nrow(pred_entrega), "clientes de", PARAM$future_entrega[1], "| archivo", paste0("pred_entrega_", PARAM$future_entrega[1], ".csv"), "\n")
bitacora("Entrega END")
