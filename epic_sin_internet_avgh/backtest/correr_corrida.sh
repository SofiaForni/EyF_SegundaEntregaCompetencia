#!/usr/bin/env bash
# Corre una corrida EPH_ (wf-epic de la catedra con la primigenia de la corrida).
# Si la corrida se corto, volver a correrla igual: wf-epic retoma la bayesiana desde BO_log.txt y saltea los modelitos ya grabados.
# Uso: bash correr_corrida.sh <NOMBRE>   (una corrida por vez por VM)
set -euo pipefail
NOMBRE="${1:?falta el nombre de la corrida (ver carpeta corridas/)}"
REPO="$(cd "$(dirname "$0")" && pwd)"; EXPDIR="$REPO/../exp/$NOMBRE"
[ -e "$EXPDIR/FICHA_auto.txt" ] && { echo "la corrida $NOMBRE ya termino ($EXPDIR): no se pisa"; exit 1; }
cp "$REPO/corridas/$NOMBRE/config-epic.yaml" "$REPO/config-epic.yaml"
mkdir -p "$EXPDIR"
[ -f "$EXPDIR/BO_log.txt" ] && echo "$NOMBRE: hay BO_log.txt con $(( $(wc -l < "$EXPDIR/BO_log.txt") - 1 )) evaluaciones, se retoma"
cd "$REPO"
INICIO="$(date '+%Y-%m-%d %H:%M:%S')"
echo "===== $INICIO arranque" >> "$EXPDIR/corrida.log"
/usr/bin/time -v -o "$EXPDIR/time_v.txt" Rscript wf_epic.R >> "$EXPDIR/corrida.log" 2>&1 || { echo "TERMINO CON ERROR (ver $EXPDIR/corrida.log)"; exit 1; }
FIN="$(date '+%Y-%m-%d %H:%M:%S')"
test -f "$EXPDIR/resultado_primigenia.csv" || { echo "no se genero resultado_primigenia.csv (ver corrida.log)"; exit 1; }
cp "$REPO/wf_epic.R" "$EXPDIR/"
{
  echo "corrida: $NOMBRE (wf-epic de la catedra, sin internet, con _avgh, mes de test movible)"; echo "inicio: $INICIO"; echo "fin: $FIN"
  echo "maquina: $(hostname) | $(nproc) CPU | $(free -g | awk '/Mem:/{print $2}') GB RAM"
  echo "RAM maxima (KB): $(grep 'Maximum resident' "$EXPDIR/time_v.txt" | awk '{print $NF}')"
  echo "R: $(Rscript -e 'cat(R.version.string)' 2>/dev/null)"
  echo "--- huellas"; (cd "$EXPDIR" && sha256sum $(ls -p | grep -v /))
} > "$EXPDIR/FICHA_auto.txt"
cat "$EXPDIR/FICHA_auto.txt"
echo "Salidas en $EXPDIR."
