#!/bin/bash
# Retira todo lo que instaló el laboratorio: servicios, disco simulado, aplicaciones,
# configuración y usuario. No toca nada que no lleve la marca del laboratorio.

# Con "sh desinstalar.sh" se usaría dash, que no entiende la sintaxis de bash.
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
    if ! command -v sudo >/dev/null 2>&1; then
        error "Se necesitan permisos administrativos."
        exit 1
    fi
    exec sudo -- /bin/bash "$(readlink -f -- "${BASH_SOURCE[0]}")" "$@"
fi

comprobar_rutas_ajenas

hubo_algo=0

# 1. Servicios y disco simulado. Si el disco está en uso, se detiene sin borrar nada más.
parar_laboratorio
for unidad in "$PANEL.service" "$RECOLECTOR.service" "$UNIDAD_MONTAJE"; do
    if [[ -f "$DIR_UNIDADES/$unidad" ]]; then
        rm -f -- "${DIR_UNIDADES:?}/${unidad:?}"
        hubo_algo=1
    fi
done
if (( hubo_algo )); then
    systemctl daemon-reload
    systemctl reset-failed "$PANEL" "$RECOLECTOR" "$UNIDAD_MONTAJE" 2>/dev/null || true
fi

# 2. Archivos, uno por uno: si alguien guardó algo más en esas carpetas, se conserva.
retirar_carpeta() {
    local carpeta=$1 archivo
    shift
    [[ -f "$carpeta/$MARCA" ]] || return 0
    for archivo in "$@" "$MARCA"; do
        rm -f -- "${carpeta:?}/${archivo:?}"
    done
    rmdir -- "$carpeta" 2>/dev/null \
        || echo "AVISO: $carpeta contiene otros archivos; se conserva." >&2
    hubo_algo=1
}
retirar_carpeta "$DIR_APP" panel.py recolector.py
retirar_carpeta "$DIR_CONF" recolector.conf
retirar_carpeta "$DIR_DISCO" disco.img

# 3. Usuario del laboratorio (userdel borra también su grupo) y carpeta de montaje, que ya
#    está vacía. Sin rastro del laboratorio, una carpeta vacía con ese nombre no se toca.
if usuario_es_del_lab; then
    userdel "$USUARIO"
    hubo_algo=1
fi
if (( hubo_algo )) && [[ -d "$MONTAJE" ]]; then
    rmdir -- "$MONTAJE"
fi

if (( hubo_algo )); then
    correcto "Laboratorio retirado."
else
    echo "No hay nada del laboratorio que desinstalar."
fi
