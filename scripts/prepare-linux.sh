#!/usr/bin/env bash
set -Eeuo pipefail

readonly RULE_FILE=/etc/udev/rules.d/99-uinput.rules
readonly MODULES_FILE=/etc/modules-load.d/gamepadroid-uinput.conf
readonly UDEV_RULE='KERNEL=="uinput", MODE="0660", GROUP="input", OPTIONS+="static_node=uinput"'

fail() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

if (( EUID != 0 )); then
    target_user=$(id -un)
    command -v sudo >/dev/null 2>&1 || fail "No se encontro sudo."
    exec sudo env GAMEPADROID_TARGET_USER="$target_user" bash "$0" "$@"
fi

target_user="${GAMEPADROID_TARGET_USER:-${SUDO_USER:-}}"
[[ -n "$target_user" && "$target_user" != root ]] || \
    fail "Ejecuta el script desde tu cuenta normal, no desde una sesion root."
id -u "$target_user" >/dev/null 2>&1 || fail "No existe el usuario '$target_user'."

for tool in getent groupadd usermod modprobe udevadm; do
    command -v "$tool" >/dev/null 2>&1 || fail "No se encontro el comando requerido: $tool."
done

printf '%s\n' \
    "Esta configuracion agrega '$target_user' al grupo input." \
    "Ese grupo permite acceso a dispositivos de entrada del sistema." \
    "Se configurara uinput y se solicitara permiso de administrador."
[[ -r /dev/tty ]] || fail "Ejecuta este script desde una terminal interactiva."
if ! read -r -p "¿Continuar? [s/N] " answer </dev/tty; then
    fail "No se pudo leer la confirmacion."
fi
case "$answer" in
    s|S|si|SI|Si|sI) ;;
    *) printf 'No se realizaron cambios.\n'; exit 0 ;;
esac

if ! getent group input >/dev/null 2>&1; then
    groupadd --system input
fi

for directory in /etc/udev/rules.d /etc/modules-load.d; do
    mkdir -p "$directory"
done

ensure_line() {
    local file="$1"
    local line="$2"
    if [[ -e "$file" && ! -f "$file" ]]; then
        fail "La ruta '$file' existe y no es un archivo regular."
    fi
    if [[ -f "$file" ]]; then
        grep -Fqx -- "$line" "$file" || printf '%s\n' "$line" >> "$file"
    else
        printf '%s\n' "$line" > "$file"
        chmod 0644 "$file"
    fi
}

ensure_line "$RULE_FILE" "$UDEV_RULE"
ensure_line "$MODULES_FILE" uinput
udevadm control --reload-rules
modprobe uinput
udevadm trigger --action=add --subsystem-match=misc --sysname-match=uinput
[[ -c /dev/uinput ]] || fail "No se creo /dev/uinput; revisa el soporte uinput de tu kernel."
usermod -aG input "$target_user"

printf '\nConfiguracion completada para %s.\n' "$target_user"
printf 'Cierra sesion y vuelve a entrar para aplicar el nuevo grupo.\n'
