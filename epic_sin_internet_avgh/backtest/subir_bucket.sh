#!/usr/bin/env bash
# BUCKET: sube a Cloud Storage la carpeta de una corrida, comprimida. Lo llama lanzar.sh al terminar cada corrida.
# Uso: bash subir_bucket.sh <NOMBRE>   El bucket sale de ~/eph/BUCKET (lo escribe preparar_vm.sh).
# Nunca frena la cadena: si la subida falla, lo anota y sigue.
NOMBRE="${1:?falta el nombre de la corrida}"
BASE="$HOME/eph"; EXP="$BASE/exp"
[ -s "$BASE/BUCKET" ] || { echo "BUCKET: sin bucket configurado, no se sube $NOMBRE"; exit 0; }
DESTINO="$(cat "$BASE/BUCKET")/eph"
[ -d "$EXP/$NOMBRE" ] || { echo "BUCKET: no existe $EXP/$NOMBRE"; exit 0; }
TGZ="/tmp/${NOMBRE}.tgz"
for intento in 1 2 3; do
  if tar czf "$TGZ" -C "$EXP" "$NOMBRE" && gcloud storage cp "$TGZ" "$DESTINO/${NOMBRE}.tgz" --quiet; then
    rm -f "$TGZ"
    echo "$(date '+%Y-%m-%d %H:%M:%S') $NOMBRE subida a $DESTINO/${NOMBRE}.tgz" | tee -a "$BASE/subidas.log"
    exit 0
  fi
  sleep 60
done
rm -f "$TGZ"
echo "$(date '+%Y-%m-%d %H:%M:%S') $NOMBRE NO se pudo subir (los archivos siguen en $EXP/$NOMBRE)" | tee -a "$BASE/subidas.log"
exit 0
