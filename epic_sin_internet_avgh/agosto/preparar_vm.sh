#!/usr/bin/env bash
# Prepara la VM una sola vez. Uso: bash preparar_vm.sh /ruta/a/competencia_02_crudo.csv.gz [gs://NOMBRE_DEL_BUCKET]   (bucket opcional)
# Estructura que deja:  ~/epe/datasets/competencia_02_crudo.csv  ~/epe/exp/  ~/epe/repo/ (este kit)
set -euo pipefail
[ -x /usr/bin/time ] || { echo "instalando /usr/bin/time"; sudo apt-get update -qq && sudo apt-get install -y -qq time; }
[ -x /usr/bin/time ] || { echo "ERROR: falta /usr/bin/time (sudo apt-get install time)"; exit 1; }
GZ="${1:?falta la ruta a competencia_02_crudo.csv.gz}"
BUCKET="${2:-}"; BUCKET="${BUCKET%/}"   # opcional: sin bucket, las corridas quedan solo en la VM
[ -z "$BUCKET" ] || case "$BUCKET" in gs://*) ;; *) echo "el bucket tiene que empezar con gs://"; exit 1;; esac
BASE="$HOME/epe"
mkdir -p "$BASE/datasets" "$BASE/exp" "$BASE/repo"
cp -r "$(dirname "$0")"/. "$BASE/repo/"
if [ ! -f "$BASE/datasets/competencia_02_crudo.csv" ]; then
  gzip -dc "$GZ" > "$BASE/datasets/competencia_02_crudo.csv"
fi
echo "filas (con encabezado): $(wc -l < "$BASE/datasets/competencia_02_crudo.csv")   (esperado 4707496: 4.707.495 filas + encabezado)"
# carpeta personal de paquetes (en una VM nueva no existe y R intenta instalar en una carpeta del sistema)
Rscript -e 'dir.create(Sys.getenv("R_LIBS_USER"), recursive = TRUE, showWarnings = FALSE)'
Rscript -e 'options(repos = "https://cloud.r-project.org"); p <- c("data.table","R.utils","rlist","rlang","primes","bbotk","mlr3","mlr3mbo","mlr3learners","DiceKriging","lightgbm","yaml","paradox","remotes","Rcpp","lubridate"); f <- p[!sapply(p, requireNamespace, quietly = TRUE)]; if (length(f)) install.packages(f); print(sapply(p, requireNamespace, quietly = TRUE))'
# ulimit (lo carga BF_nuevo) NO esta en CRAN: se instala desde GitHub (krlmlr/ulimit, archivado en 2019)
Rscript -e 'if (!requireNamespace("ulimit", quietly = TRUE)) remotes::install_github("krlmlr/ulimit", upgrade = "never"); stopifnot(requireNamespace("ulimit", quietly = TRUE)); cat("ulimit OK\n")'
cd "$BASE/repo" && sha256sum -c HUELLAS.txt --quiet && echo "kit verificado (huellas OK)"
# BUCKET: prueba de escritura. Falla si la VM tiene Storage en "solo lectura" (lo que GCP pone por defecto).
PRUEBA="$BUCKET/epe/prueba_$(hostname).txt"
if [ -z "$BUCKET" ]; then
  rm -f "$BASE/BUCKET"; echo "sin bucket: las corridas quedan solo en ~/epe/exp (no se suben)"
elif echo "prueba $(date)" | gcloud storage cp - "$PRUEBA" --quiet && gcloud storage rm "$PRUEBA" --quiet; then
  echo "$BUCKET" > "$BASE/BUCKET"; echo "bucket OK: cada corrida se sube a $BUCKET/epe/ al terminar"
else
  echo "ERROR: no se puede escribir en $BUCKET. Ver LEEME.md (seccion Bucket)."; exit 1
fi
echo "Listo. Siguiente (las 10): bash ~/epe/repo/lanzar.sh EPE_pri01_106937 EPE_pri02_388897 EPE_pri03_458239 EPE_pri04_587429 EPE_pri05_312311 EPE_pri06_394507 EPE_pri07_687691 EPE_pri08_207509 EPE_pri09_539351 EPE_pri10_455993"
