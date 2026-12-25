# shellcheck shell=bash
# Constantes y funciones compartidas por los scripts del laboratorio.
# Se carga con "source"; no se ejecuta directamente.
# shellcheck disable=SC2034  # varias constantes solo las usan los otros scripts

readonly PUERTO=8083
readonly URL="http://localhost:$PUERTO"
readonly USUARIO=labsala
readonly PANEL=labsala-panel
readonly RECOLECTOR=labsala-recolector
readonly UNIDAD_MONTAJE=srv-labsala.mount
readonly DIR_APP=/opt/labsala
readonly DIR_CONF=/etc/labsala
readonly CONF="$DIR_CONF/recolector.conf"
readonly DIR_DISCO=/var/lib/labsala
readonly DISCO="$DIR_DISCO/disco.img"
readonly MONTAJE=/srv/labsala
readonly DIR_UNIDADES=/etc/systemd/system
readonly TAMANO_MB=100
# Primera línea de los archivos del laboratorio y descripción de su usuario: sirven para
# no tocar nunca nada que no haya creado el laboratorio.
readonly FIRMA='lab-soporte-500 (instalado por instalar.sh)'
# Archivo vacío que marca como propias las carpetas del laboratorio.
readonly MARCA=.lab-soporte-500

info()     { printf '\033[1;34m[INFO]\033[0m %s\n' "$*"; }
correcto() { printf '\033[1;32m[OK]\033[0m %s\n' "$*"; }
error()    { printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2; }

# Código HTTP del panel (000 si no hay respuesta).
# --noproxy: un http_proxy configurado (por ejemplo, hacia Burp) desviaría la petición.
codigo_http() {
    curl --silent --noproxy '*' --max-time 5 --output /dev/null \
        --write-out '%{http_code}' "$URL/" 2>/dev/null || true
}

# Espera hasta 10 segundos a que el panel responda con el código indicado.
esperar_codigo() {
    local _
    for _ in {1..50}; do
        [[ $(codigo_http) == "$1" ]] && return 0
        sleep 0.2
    done
    return 1
}

# Aborta si el puerto lo usa otro programa.
comprobar_puerto() {
    local ocupado
    ocupado=$(ss -Hltnp "sport = :$PUERTO")
    if [[ -n "$ocupado" ]] && ! systemctl is-active --quiet "$PANEL"; then
        error "El puerto $PUERTO ya está en uso por otro programa:"
        echo "$ocupado" >&2
        return 1
    fi
}

usuario_es_del_lab() {
    [[ $(getent passwd "$USUARIO" | cut -d: -f5) == "$FIRMA" ]]
}

# Los archivos, carpetas y usuarios que ya existen y no son del laboratorio no se tocan.
comprobar_rutas_ajenas() {
    local ruta
    for ruta in "$DIR_APP" "$DIR_CONF" "$DIR_DISCO"; do
        if [[ -L "$ruta" ]] || [[ -e "$ruta" && ! -f "$ruta/$MARCA" ]]; then
            error "$ruta ya existe y no es del laboratorio; no se modifica nada."
            return 1
        fi
    done
    for ruta in "$PANEL.service" "$RECOLECTOR.service" "$UNIDAD_MONTAJE"; do
        ruta="$DIR_UNIDADES/$ruta"
        if [[ -L "$ruta" ]] || { [[ -e "$ruta" ]] && ! grep -qF -- "$FIRMA" "$ruta"; }; then
            error "$ruta ya existe y no es del laboratorio; no se modifica nada."
            return 1
        fi
    done
    if mountpoint -q "$MONTAJE" && ! disco_del_lab_montado; then
        error "$MONTAJE tiene montado otro disco; no se modifica nada."
        return 1
    fi
    if [[ -L "$MONTAJE" ]] || { [[ -e "$MONTAJE" ]] && ! mountpoint -q "$MONTAJE" \
        && [[ -n "$(ls -A "$MONTAJE" 2>/dev/null)" ]]; }; then
        error "$MONTAJE ya existe y no está vacía; no se modifica nada."
        return 1
    fi
    if getent passwd "$USUARIO" >/dev/null && ! usuario_es_del_lab; then
        error "Ya existe un usuario '$USUARIO' que no es del laboratorio; no se modifica nada."
        return 1
    fi
    if getent group "$USUARIO" >/dev/null && ! getent passwd "$USUARIO" >/dev/null; then
        error "Ya existe un grupo '$USUARIO' que no es del laboratorio; no se modifica nada."
        return 1
    fi
}

# Comprueba que en $MONTAJE está el disco simulado y no el disco real del equipo.
disco_del_lab_montado() {
    local dispositivo
    dispositivo=$(findmnt -n -o SOURCE --mountpoint "$MONTAJE" 2>/dev/null) || return 1
    [[ "$dispositivo" == /dev/loop* ]] || return 1
    [[ $(losetup -n -O BACK-FILE "$dispositivo" 2>/dev/null) == "$DISCO" ]]
}

laboratorio_instalado() {
    [[ -f "$DIR_APP/$MARCA" && -f "$DISCO" && -f "$DIR_UNIDADES/$PANEL.service" \
        && -f "$DIR_UNIDADES/$RECOLECTOR.service" && -f "$DIR_UNIDADES/$UNIDAD_MONTAJE" ]]
}

# Para los servicios y desmonta el disco simulado.
parar_laboratorio() {
    systemctl stop "$PANEL" "$RECOLECTOR" 2>/dev/null || true
    systemctl stop "$UNIDAD_MONTAJE" 2>/dev/null || true
    if mountpoint -q "$MONTAJE" && disco_del_lab_montado; then
        umount -- "$MONTAJE" 2>/dev/null || true
    fi
    if mountpoint -q "$MONTAJE"; then
        error "No se puede desmontar $MONTAJE: lo está usando otro programa o terminal."
        echo "       Sal de esa carpeta (cd ~), cierra lo que la use y vuelve a intentarlo." >&2
        return 1
    fi
}
