#!/usr/bin/env bash
# EPH: copia el avance de ~/eph/exp al bucket (gs://BUCKET/eph/en_curso/), sin tocar las corridas.
# Uso: bash subir_avance.sh        una vez
#      bash subir_avance.sh loop   cada 30 minutos (lo arranca lanzar.sh y lo frena al terminar la cadena)
# El bucket sale de ~/eph/BUCKET (lo escribe preparar_vm.sh). Sin bucket no hace nada. Nunca frena la cadena.
BASE="$HOME/eph"
[ -s "$BASE/BUCKET" ] || exit 0
DESTINO="$(cat "$BASE/BUCKET")/eph/en_curso"
# Sube una FOTO fija de exp/ (copiada a /tmp): los logs que R escribe mientras tanto no hacen fallar la subida.
subir() {
  FOTO="$(mktemp -d /tmp/avance_XXXX)"
  cp -r "$BASE/exp/." "$FOTO/" 2> /dev/null
  if gcloud storage rsync -r --continue-on-error "$FOTO" "$DESTINO" > "$BASE/subir_avance_ultimo.log" 2>&1; then
    echo "$(date '+%Y-%m-%d %H:%M:%S') avance subido a $DESTINO ($(du -sh "$FOTO" | cut -f1))" >> "$BASE/subidas.log"
  else
    echo "$(date '+%Y-%m-%d %H:%M:%S') avance NO se pudo subir (detalle en subir_avance_ultimo.log): $(tail -1 "$BASE/subir_avance_ultimo.log")" >> "$BASE/subidas.log"
  fi
  rm -rf "$FOTO"
}
if [ "${1:-}" = "loop" ]; then
  sleep 600; subir   # la primera a los 10 minutos, para ver enseguida que anda
  while true; do sleep 1800; subir; done
else
  subir
fi
