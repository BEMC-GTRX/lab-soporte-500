#!/bin/bash
# Instala el laboratorio funcionando: un panel de temperaturas en localhost:8083, el
# recolector que le da los datos y un disco de datos simulado de 100 MB.
# Si ya estaba instalado, lo deja como nuevo. Para provocar la avería: sudo ./romper.sh

# Con "sh instalar.sh" se usaría dash, que no entiende la sintaxis de bash.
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
umask 022

ORIGEN="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly ORIGEN
# shellcheck source=comun.sh
source "$ORIGEN/comun.sh"

# Reejecuta el script con sudo si el usuario no es root.
if [[ $EUID -ne 0 ]]; then
    if ! command -v sudo >/dev/null 2>&1; then
        error "La instalación necesita permisos administrativos y sudo no está instalado."
        exit 1
    fi
    info "Se solicitarán permisos de administrador para instalar el laboratorio."
    exec sudo -- /bin/bash "$(readlink -f -- "${BASH_SOURCE[0]}")" "$@"
fi

# Parrot deriva de Debian y usa apt-get. Se evita modificar otros sistemas.
if [[ ! -r /etc/os-release ]]; then
    error "No se puede identificar el sistema operativo."
    exit 1
fi
# shellcheck source=/dev/null
source /etc/os-release
if [[ "${ID:-}" != "debian" && "${ID_LIKE:-}" != *debian* ]]; then
    error "Este instalador está preparado para Debian, Parrot OS y derivados."
    exit 1
fi
if [[ ! -d /run/systemd/system ]]; then
    error "El laboratorio necesita systemd, y este sistema no lo está usando."
    exit 1
fi

# Comprobaciones previas: si algo no cuadra, se aborta antes de modificar nada.
comprobar_rutas_ajenas
if command -v ss >/dev/null 2>&1; then
    comprobar_puerto
fi
libre_mb=$(df --output=avail -BM /var/lib | tail -n 1 | tr -dc '0-9')
if (( libre_mb < TAMANO_MB + 400 )); then
    error "Hacen falta al menos $((TAMANO_MB + 400)) MB libres en /var/lib y hay $libre_mb MB."
    exit 1
fi

# 1. Programas necesarios: solo se instalan los que falten.
paquetes=()
command -v curl >/dev/null 2>&1 || paquetes+=(curl)
command -v ss >/dev/null 2>&1 || paquetes+=(iproute2)
command -v ps >/dev/null 2>&1 || paquetes+=(procps)
command -v lsof >/dev/null 2>&1 || paquetes+=(lsof)
command -v mkfs.ext4 >/dev/null 2>&1 || paquetes+=(e2fsprogs)
[[ -x /usr/bin/python3 ]] || paquetes+=(python3)
if (( ${#paquetes[@]} > 0 )); then
    info "Actualizando el índice de paquetes..."
    apt-get update
    info "Instalando: ${paquetes[*]}"
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${paquetes[@]}"
    comprobar_puerto
else
    correcto "Los programas necesarios ya están instalados."
fi

# 2. Si ya estaba instalado, se para antes de rehacerlo.
parar_laboratorio

completado=0
avisar_fallo() {
    if (( ! completado )); then
        error "La instalación no terminó. Para retirar lo que quedó a medias: ./desinstalar.sh"
    fi
}
trap avisar_fallo EXIT

# 3. Usuario sin privilegios para los servicios (sin contraseña, sin carpeta, sin acceso).
if ! getent passwd "$USUARIO" >/dev/null; then
    useradd --system --user-group --no-create-home --home-dir /nonexistent \
        --shell /usr/sbin/nologin --comment "$FIRMA" "$USUARIO"
fi

# 4. Aplicaciones, configuración y unidades de systemd.
info "Instalando el panel y el recolector..."
install -d -m 755 "$DIR_APP" "$DIR_CONF" "$DIR_DISCO"
install -m 644 /dev/null "$DIR_APP/$MARCA"
install -m 644 /dev/null "$DIR_CONF/$MARCA"
install -m 644 /dev/null "$DIR_DISCO/$MARCA"
install -m 644 "$ORIGEN/app/panel.py" "$ORIGEN/app/recolector.py" "$DIR_APP/"
install -m 644 "$ORIGEN/sistema/recolector.conf" "$CONF"
install -m 644 "$ORIGEN/sistema/$PANEL.service" "$ORIGEN/sistema/$RECOLECTOR.service" \
    "$ORIGEN/sistema/$UNIDAD_MONTAJE" "$DIR_UNIDADES/"

# 5. Disco de datos simulado: un archivo de tamaño fijo con su propio sistema de archivos.
#    Los servicios solo escriben dentro de él, así que el disco real no se puede llenar.
info "Preparando los datos del laboratorio..."
rm -f -- "${DISCO:?}"
if ! fallocate -l "${TAMANO_MB}M" "$DISCO" 2>/dev/null; then
    dd if=/dev/zero of="$DISCO" bs=1M count="$TAMANO_MB" status=none
fi
chmod 600 "$DISCO"
mkfs.ext4 -q -F -b 4096 -m 0 -L labsala \
    -E lazy_itable_init=0,lazy_journal_init=0 "$DISCO"
systemctl daemon-reload
systemctl start "$UNIDAD_MONTAJE"
if ! disco_del_lab_montado; then
    error "El disco simulado no se montó en $MONTAJE."
    exit 1
fi
install -d -m 755 -o "$USUARIO" -g "$USUARIO" "$MONTAJE/panel" "$MONTAJE/recolector"

# 6. Servicios (no se habilitan al arrancar el equipo).
systemctl reset-failed "$PANEL" "$RECOLECTOR" 2>/dev/null || true
systemctl start "$RECOLECTOR" "$PANEL"
if ! esperar_codigo 200; then
    error "El panel no respondió 200. Mira el motivo con: sudo journalctl -u $PANEL -n 20"
    exit 1
fi
completado=1

printf '\n'
correcto "Laboratorio listo en $URL/ (responde 200 OK)."
printf 'Para provocar la avería: %s\n' "sudo ./romper.sh"
