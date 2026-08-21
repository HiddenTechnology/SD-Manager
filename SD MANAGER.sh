#!/bin/bash
# =========================================================
# SD MANAGER - R36S / ArkOS
# Montar / Desmontar SD2 (detecção melhorada de partição)
# =========================================================

if [ "$(id -u)" -ne 0 ]; then
    exec sudo -- "$0" "$@"
fi

set -euo pipefail

CURR_TTY="/dev/tty1"

export LANG=C.UTF-8
export LC_ALL=C.UTF-8
export TERM=linux
unset FBTERM

printf "\033c" > "$CURR_TTY"
printf "\e[?25l" > "$CURR_TTY"
setfont /usr/share/consolefonts/Lat7-Terminus16.psf.gz 2>/dev/null || true
printf "\033c" > "$CURR_TTY"
printf "SD MANAGER\nPlease wait..." > "$CURR_TTY"
sleep 1

safe_msgbox() {
    dialog --msgbox "\( {1:-Done.}" " \){2:-10}" "${3:-55}" > "$CURR_TTY" || true
}

safe_infobox() {
    dialog --infobox "\( {1:-Working...}" " \){2:-5}" "${3:-50}" > "$CURR_TTY" || true
}

ExitAll() {
    printf "\033c" > "$CURR_TTY"
    printf "\e[?25h" > "$CURR_TTY"
    pkill -f "gptokeyb -1" 2>/dev/null || true
    exit 0
}

trap ExitAll EXIT SIGINT SIGTERM

# Gamepad
if command -v /opt/inttools/gptokeyb &> /dev/null; then
    [[ -e /dev/uinput ]] && chmod 666 /dev/uinput 2>/dev/null || true
    export SDL_GAMECONTROLLERCONFIG_FILE="/opt/inttools/gamecontrollerdb.txt"
    pkill -f "gptokeyb -1" 2>/dev/null || true
    /opt/inttools/gptokeyb -1 "SDManager.sh" -c "/opt/inttools/keys.gptk" >/dev/null 2>&1 &
fi

# ---------------------------------------------------------
# Detecta a partição CORRETA do SD2 (a maior / EASYROMS)
# ---------------------------------------------------------
get_sd2_device() {
    # Primeiro tenta pelo label
    for label in EASYROMS easyroms ROMS roms; do
        if [ -e "/dev/disk/by-label/$label" ]; then
            realpath=$(readlink -f "/dev/disk/by-label/$label" 2>/dev/null)
            if echo "$realpath" | grep -q "mmcblk1"; then
                echo "$realpath"
                return
            fi
        fi
    done

    # Se não achar pelo label, pega a maior partição do mmcblk1
    local best=""
    local best_size=0

    for part in /dev/mmcblk1p*; do
        if [ -b "$part" ]; then
            size=$(lsblk -bno SIZE "$part" 2>/dev/null || echo 0)
            if [ "$size" -gt "$best_size" ]; then
                best_size=$size
                best=$part
            fi
        fi
    done

    if [ -n "$best" ]; then
        echo "$best"
        return
    fi

    # Fallback
    if [ -b /dev/mmcblk1p1 ]; then
        echo "/dev/mmcblk1p1"
    elif [ -b /dev/mmcblk1 ]; then
        echo "/dev/mmcblk1"
    else
        echo ""
    fi
}

is_sd2_mounted() {
    mountpoint -q /roms2 2>/dev/null
}

get_status() {
    local sd2_dev
    sd2_dev=$(get_sd2_device)

    if [ -z "$sd2_dev" ]; then
        echo "SD2 nao detectado"
        return
    fi

    if is_sd2_mounted; then
        free=$(df -h /roms2 2>/dev/null | awk 'NR==2 {print $4}')
        echo "SD2 montado | Livre: $free"
    else
        echo "SD2 detectado (nao montado)"
    fi
}

# ---------------------------------------------------------
montar_sd2() {
    local sd2_dev
    sd2_dev=$(get_sd2_device)

    if [ -z "$sd2_dev" ]; then
        safe_msgbox "Nenhum cartao SD2 detectado no slot TF2." 7 45
        return
    fi

    if is_sd2_mounted; then
        safe_msgbox "SD2 ja esta montado em /roms2" 7 40
        return
    fi

    safe_infobox "Montando a particao correta...\n$sd2_dev" 6 50
    sleep 1

    # Desmonta se algo estiver montado errado
    umount /roms2 2>/dev/null || true
    mkdir -p /roms2

    local fs
    fs=$(lsblk -no FSTYPE "$sd2_dev" 2>/dev/null || echo "exfat")
    if [ "$fs" = "ntfs" ]; then
        fs="ntfs-3g"
    fi

    if mount -t "$fs" "$sd2_dev" /roms2 -o uid=1000,gid=1000,umask=000 2>/dev/null || \
       mount -t "$fs" "$sd2_dev" /roms2 -o uid=1000,gid=1000 2>/dev/null || \
       mount "$sd2_dev" /roms2 2>/dev/null; then

        chmod -R 777 /roms2 2>/dev/null || true
        chown -R ark:ark /roms2 2>/dev/null || true

        safe_msgbox "SD2 montado com sucesso!\n\nParticao: $sd2_dev\nLocal: /roms2\n\nAgora abra o 351Files\ne va ate /roms2" 12 50
    else
        safe_msgbox "Falha ao montar a particao:\n$sd2_dev\n\nTente novamente." 9 45
    fi
}

desmontar_sd2() {
    if ! is_sd2_mounted; then
        safe_msgbox "SD2 nao esta montado." 6 35
        return
    fi

    safe_infobox "Desmontando SD2..." 5 35
    sleep 1
    sync

    if umount /roms2 2>/dev/null; then
        safe_msgbox "SD2 desmontado com sucesso." 6 40
    else
        umount -l /roms2 2>/dev/null || true
        safe_msgbox "SD2 desmontado." 6 35
    fi
}

# ---------------------------------------------------------
TopMenu() {
    while true; do
        local STATUS
        STATUS=$(get_status)

        local CH
        CH=$(dialog --output-fd 1 \
            --backtitle "SD MANAGER - R36S" \
            --title "SD MANAGER" \
            --menu "Status: $STATUS\n\nEscolha uma opcao:" 14 52 6 \
            1 "Montar SD2" \
            2 "Desmontar SD2" \
            3 "Sair" \
            2>"$CURR_TTY") || ExitAll

        case "$CH" in
            1) montar_sd2 ;;
            2) desmontar_sd2 ;;
            3) ExitAll ;;
            *) ExitAll ;;
        esac
    done
}

printf "\033c" > "$CURR_TTY"
TopMenu