#!/usr/bin/env bash
# Lanza corridas, una detras de otra, como servicio de systemd del usuario: siguen aunque se cierre el SSH.
# No necesita sudo; si necesita "linger" activado una vez: loginctl enable-linger  (control: loginctl show-user $USER -p Linger)
# (Con nohup no alcanza: al cerrarse la sesion del navegador, systemd mata los procesos del usuario. Paso el 17/11.)
# Uso: bash lanzar.sh EPE_a [EPE_b ...]        corridas nuevas
#      Una corrida cortada se reanuda lanzandola de nuevo igual (wf-epic retoma solo la BO y los modelos finales)
set -euo pipefail
REPO="$(cd "$(dirname "$0")" && pwd)"
SCRIPT=correr_corrida.sh
[ $# -ge 1 ] || { echo "falta al menos un nombre de corrida (ver $REPO/corridas/)"; exit 1; }
[ -s "$HOME/epe/BUCKET" ] || echo "aviso: sin bucket, las corridas quedan solo en la VM"
for c in "$@"; do [ -d "$REPO/corridas/$c" ] || { echo "no existe la corrida $c en $REPO/corridas/"; exit 1; }; done
[ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" = "yes" ] || loginctl enable-linger || true
[ "$(loginctl show-user "$USER" -p Linger --value 2>/dev/null)" = "yes" ] || { echo "linger no activado: sin eso la corrida muere al cerrar el SSH. Probar: loginctl enable-linger"; exit 1; }
UNIDAD="epe_$(date +%m%d_%H%M%S)"
systemd-run --user --unit="$UNIDAD" --working-directory="$HOME" \
  bash -c "{ bash '$REPO/subir_avance.sh' loop & SYNC=\$!; for c in $*; do bash '$REPO/$SCRIPT' \$c; bash '$REPO/subir_bucket.sh' \$c; done; kill \$SYNC 2>/dev/null; bash '$REPO/subir_avance.sh'; } > '$HOME/cadena_$UNIDAD.log' 2>&1"
sleep 3
systemctl --user status "$UNIDAD" --no-pager | grep -E "^●|Active:"
echo "Ya se puede cerrar la ventana. Avance: bash $REPO/estado.sh | Frenar: systemctl --user stop $UNIDAD | Registro: ~/cadena_$UNIDAD.log"
