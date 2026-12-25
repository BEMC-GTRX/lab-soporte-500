#!/bin/bash
# ¡ALTO! Si quieres resolver el reto, no leas este archivo: aquí está la avería.
# Ejecútalo sin mirarlo: sudo ./romper.sh
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
#
# Qué hace: deja el recolector en modo debug, llena el disco simulado con su registro y
# borra ese registro mientras el recolector lo mantiene abierto. El espacio sigue ocupado
# aunque el archivo ya no se vea, y el panel responde 500 porque no puede escribir.
# Todo ocurre dentro del disco simulado de 100 MB; el disco real no se toca.

# Con "sh romper.sh" se usaría dash, que no entiende la sintaxis de bash.
if [ -z "${BASH_VERSION:-}" ]; then
    exec /bin/bash "$0" "$@"
fi
# Entorno limpio: con "su" (sin "-") se heredaría el del usuario (PATH sin /usr/sbin,
# funciones exportadas, TMPDIR...), que podría hacer que root ejecute código ajeno.
if [[ -z "${LAB_ENTORNO_LIMPIO:-}" ]]; then
    exec /usr/bin/env -i LAB_ENTORNO_LIMPIO=1 TERM="${TERM:-dumb}" LANG="${LANG:-C.UTF-8}" \
        PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
        /bin/bash --norc --noprofile "$(/usr/bin/readlink -f -- "${BASH_SOURCE[0]}")" "$@"
fi
set -euo pipefail

ORIGEN="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly ORIGEN
# shellcheck source=comun.sh
source "$ORIGEN/comun.sh"

if [[ $EUID -ne 0 ]]; then
    error "Ejecuta este script con sudo: sudo ./romper.sh"
    exit 1
fi
if ! laboratorio_instalado; then
    error "El laboratorio no está instalado. Ejecuta primero ./instalar.sh"
    exit 1
fi
# Seguridad: solo se escribe si en $MONTAJE está el disco simulado, nunca el disco real.
if ! disco_del_lab_montado || ! systemctl is-active --quiet "$PANEL"; then
    error "El laboratorio está apagado (pasa al reiniciar el equipo). Ejecuta ./instalar.sh"
    exit 1
fi
if [[ $(codigo_http) == 500 ]]; then
    echo "El laboratorio ya está averiado: te toca repararlo."
    echo "Para empezar de cero: ./instalar.sh y después sudo ./romper.sh"
    exit 0
fi

echo "Preparando la avería (tarda unos segundos)..."
readonly REGISTRO="$MONTAJE/recolector/recolector.log"
systemctl stop "$RECOLECTOR"
sed -i 's/^NIVEL_LOG=.*/NIVEL_LOG=debug/' "$CONF"

# Simula el registro que el recolector habría escrito durante los últimos minutos. Deja
# 1 MB libre para que el propio recolector termine de llenar el disco simulado.
libre=$(df --output=avail -B1 "$MONTAJE" | tail -n 1 | tr -dc '0-9')
/usr/bin/python3 -I - "$REGISTRO" "$(( libre - 1048576 ))" <<'PY'
import sys
from datetime import datetime, timedelta

ruta, limite = sys.argv[1], int(sys.argv[2])
SEGUNDOS = 0.02                         # una vuelta de los 32 sensores
vueltas = limite // (32 * 78)
inicio = datetime.now() - timedelta(seconds=vueltas * SEGUNDOS)
escritos = 0
with open(ruta, "a", encoding="utf-8") as registro:
    for vuelta in range(vueltas):
        hora = f"{inicio + timedelta(seconds=vuelta * SEGUNDOS):%Y-%m-%d %H:%M:%S.%f}"[:-3]
        texto = "".join(
            f"{hora} DEBUG rack=R{rack:02d} sensor={sensor:02d} "
            f"muestra={21 + rack * 0.7 + (vuelta + sensor) % 10 / 100:.3f} intento=1 crc=ok\n"
            for rack in range(1, 5) for sensor in range(1, 9)
        )
        escritos += len(texto)
        if escritos > limite:
            break
        registro.write(texto)
PY
chown "$USUARIO:$USUARIO" "$REGISTRO"
systemctl start "$RECOLECTOR"

fallo() {
    error "La avería no se pudo provocar. Ejecuta ./instalar.sh y vuelve a intentarlo."
    exit 1
}
esperar_codigo 500 || fallo
rm -f -- "${REGISTRO:?}"
sleep 1
[[ $(codigo_http) == 500 ]] || fallo

cat <<EOF

Avería preparada.

Un operador de la sala de servidores llama a soporte:

  «El panel de temperaturas, $URL/, me da un error y no puedo
  vigilar los racks. El turno de noche ya hizo limpieza en ese servidor, pero
  sigue igual».

Tu trabajo: averiguar qué pasa, dejarlo funcionando y que no vuelva a ocurrir.

Para comprobar el estado en cualquier momento: ./verificar.sh
EOF
