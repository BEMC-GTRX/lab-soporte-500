#!/usr/bin/env bash
# Comprueba si el panel funciona y si la reparación es definitiva.
# No necesita sudo ni modifica la configuración. Termina con:
#   0  el panel funciona y la avería no va a volver
#   1  el panel está averiado
#   2  el panel funciona, pero queda trabajo

# Con "sh verificar.sh" se usaría dash, que no entiende la sintaxis de bash.
if [ -z "${BASH_VERSION:-}" ]; then
    exec /bin/bash "$0" "$@"
fi
set -euo pipefail

ORIGEN="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly ORIGEN
# shellcheck source=comun.sh
source "$ORIGEN/comun.sh"

if ! command -v curl >/dev/null 2>&1 || ! laboratorio_instalado; then
    error "El laboratorio no está instalado. Ejecuta primero ./instalar.sh"
    exit 1
fi

averia()    { printf '\033[1;31m[AVERÍA]\033[0m %s\n' "$*" >&2; exit 1; }
pendiente() { printf '\033[1;33m[PENDIENTE]\033[0m %s\n' "$*" >&2; exit 2; }

codigo=$(codigo_http)
case $codigo in
200) correcto "$URL/ responde 200: el panel funciona." ;;
500) averia "$URL/ responde 500 Internal Server Error." ;;
000) averia "$URL/ no responde: el panel está apagado." \
            "Si has reiniciado el equipo, ejecuta ./instalar.sh" ;;
*)   averia "$URL/ responde $codigo." ;;
esac

if ! systemctl is-active --quiet "$RECOLECTOR"; then
    pendiente "Hay un servicio parado que este servidor necesita."
fi

# ¿La causa sigue activa? Se observa el servidor durante 3 segundos.
usado() { df --output=used -B1 "$MONTAJE" | tail -n 1 | tr -dc '0-9'; }
antes=$(usado)
sleep 3
if (( $(usado) - antes > 102400 )); then
    pendiente "La causa sigue ahí: tal como está el servidor, la avería volverá."
fi
correcto "El servidor está estable: no queda nada pendiente."
