#!/usr/bin/env bash
# Muestra el estado de las corridas EPE_ de la VM. Uso: bash ~/epe/repo/estado.sh
EXP=~/epe/exp
echo "=== $(hostname | cut -d. -f1) | $(date '+%d/%m %H:%M') | RAM en uso: $(free -g | awk '/Mem:/{print $3" de "$2" GB"}') | carga CPU: $(cut -d' ' -f1 /proc/loadavg) ($(nproc) = a full)"
for d in $(ls -trd $EXP/EPE_* 2>/dev/null); do
  n=$(basename "$d"); pid=$(pgrep -f "_corrida.sh $n$" | head -1)
  if [ -n "$pid" ]; then est="EN CURSO hace $(ps -o etime= -p $pid | tr -d ' ')"
  elif [ -f "$d/FICHA_auto.txt" ]; then est="TERMINADA $(grep '^fin:' $d/FICHA_auto.txt | cut -d' ' -f2-)"
  else est="CORTADA (sin ficha): relanzar igual, retoma sola"; fi
  echo; echo "--- $n: $est"
  [ -f "$d/bitacora.txt" ] && echo "    ultimo paso: $(tail -1 "$d/bitacora.txt" | cut -f1,3)"
  if [ -f "$d/BO_log.txt" ]; then
    awk -F'\t' 'NR==1{for(i=1;i<=NF;i++){if($i=="metrica")m=i;if($i=="learning_rate")l=i;if($i=="min_sum_hessian_in_leaf")s=i;if($i=="auc")a=i}}
      NR>1{n++; if(n==1||$m>b){b=$m;bl=$l;bs=$s;ba=$a}}
      END{printf "    bayesiana: %d de 18 evaluaciones | mejor ganancia validacion %.2f M (AUC %.5f, learning_rate %.3f, hessian %.4g)\n", n, b, ba, bl, bs}' "$d/BO_log.txt"
  else echo "    bayesiana: todavia no empezo (armando datos)"; fi
  [ -d "$d/modelitos" ] && echo "    modelos finales: $(ls "$d/modelitos" | wc -l) de 128"
  grep -E "GANANCIA MAXIMA|Ganancia maxima por semilla" "$d/corrida.log" 2>/dev/null | sed 's/^/    /'
  [ -f "$d/FICHA_auto.txt" ] && grep "RAM maxima" "$d/FICHA_auto.txt" | awk '{printf "    RAM maxima: %.1f GB\n", $NF/1048576}'
  grep -iE "^Error|cannot allocate|killed|Abortando" "$d/corrida.log" 2>/dev/null | tail -2 | sed 's/^/    ATENCION: /'
done
