#!/bin/bash
# Auto-configura HDMI/DisplayPort al conectarse/desconectarse (X11/xrandr).
# Por defecto duplica la pantalla (ideal para proyector/"data").
# Cambia MODE=extend-right|extend-left|mirror si quieres otro comportamiento.

MODE="${MODE:-mirror}"
LOG="$HOME/.local/state/bspwm/hdmi-autoconnect.log"
mkdir -p "$(dirname "$LOG")"

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }

get_internal() {
  xrandr --query | awk '/ connected primary/{p=$1} / connected/{if(!c)c=$1} END{if(p) print p; else if(c) print c}'
}

configure_outputs() {
  sleep 1  # dejar que el kernel/driver exponga modos
  local internal out
  internal="$(get_internal)"
  [ -z "$internal" ] && { log "sin salida interna detectada"; return; }

  # Configurar externas conectadas
  while read -r out; do
    [ -z "$out" ] && continue
    [ "$out" = "$internal" ] && continue
    case "$MODE" in
      extend-right) xrandr --output "$out" --auto --right-of "$internal" ;;
      extend-left)  xrandr --output "$out" --auto --left-of "$internal"  ;;
      *)            xrandr --output "$out" --auto --same-as "$internal"  ;;
    esac
    log "conectada: $out -> $MODE (interna: $internal)"
  done < <(xrandr --query | awk '/ connected/{print $1}')

  # Apagar externas desconectadas
  while read -r out; do
    [ -z "$out" ] && continue
    [ "$out" = "$internal" ] && continue
    xrandr --output "$out" --off 2>/dev/null && log "desconectada: $out -> off"
  done < <(xrandr --query | awk '/ disconnected/{print $1}')
}

watch() {
  log "iniciando watcher (modo=$MODE)"
  configure_outputs  # aplicar estado actual al arrancar
  udevadm monitor --udev --subsystem-match=drm | while read -r _ _ event _; do
    case "$event" in
      change*|add*|remove*)
        log "evento drm: $event"
        configure_outputs
        ;;
    esac
  done
}

case "${1:-watch}" in
  once)  configure_outputs ;;
  watch) watch ;;
  *)     echo "uso: $0 [once|watch]"; exit 1 ;;
esac
