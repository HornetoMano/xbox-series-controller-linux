#!/bin/bash
# Conectar/parear o Xbox Wireless Controller (Xbox Series X|S) via Bluetooth no Linux.
# Testado no Manjaro (Arch) com BlueZ + bluetoothctl. Veja o README.md.
#
# Uso:
#   ./conectar-xbox-series.sh
#   SCAN_SECONDS=120 ./conectar-xbox-series.sh   # janela de scan maior
#
# Fluxo: ja conectado -> ok | ja pareado -> trust+connect | senao -> scan+pair.
# Durante o scan, coloque o controle em modo de pareamento:
#   pressione o botao Xbox para ligar e segure o botao de pareamento
#   (parte superior, ao lado do USB-C) por 3s, ate a luz piscar rapido.

set -u
SCAN_SECONDS="${SCAN_SECONDS:-90}"
MAC=""

info() { timeout 5 bluetoothctl info "$1" 2>/dev/null; }
is_connected() { info "$1" | grep -q "Connected: yes"; }
find_mac() {
  local m
  m=$(timeout 5 bluetoothctl devices Paired 2>/dev/null | grep -i "Xbox Wireless Controller" | awk '{print $2}' | head -1)
  [ -z "$m" ] && m=$(timeout 5 bluetoothctl devices 2>/dev/null | grep -i "Xbox Wireless Controller" | awk '{print $2}' | head -1)
  printf '%s' "$m"
}

verify() {
  echo "--- status ---"
  info "$MAC" | grep -E "Name|Paired|Trusted|Connected|Battery" || true
  echo "--- entrada (input) ---"
  # O dispositivo uhid/input pode levar alguns segundos apos o connect.
  for _ in 1 2 3 4 5; do
    grep -qi "Xbox Wireless Controller" /proc/bus/input/devices 2>/dev/null && break
    sleep 1
  done
  grep -i -A5 "Xbox Wireless Controller" /proc/bus/input/devices 2>/dev/null || echo "Xbox ainda nao apareceu em /proc/bus/input/devices"
  ls -l /dev/input/js* 2>/dev/null || echo "nenhum /dev/input/js* (o controle conectado gera js0/eventXX)"
}

cleanup() {
  if [ -n "${BTCTL_PID:-}" ]; then
    printf 'scan off\n' >&"${BTCTL[1]}" 2>/dev/null || true
    exec {BTCTL[1]}>&- 2>/dev/null || true
    kill "$BTCTL_PID" 2>/dev/null || true
    wait "$BTCTL_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT

command -v bluetoothctl >/dev/null || { echo "ERRO: bluetoothctl nao encontrado (instale o pacote bluez)."; exit 1; }

echo "== Bluetooth =="
timeout 5 bluetoothctl power on
timeout 5 bluetoothctl pairable on

# 1) Ja conectado?
MAC=$(find_mac)
if [ -n "$MAC" ] && is_connected "$MAC"; then
  echo "OK: $MAC ja esta conectado."
  verify
  exit 0
fi

# 2) Ja pareado? So confiar + conectar (com algumas retentativas).
if [ -n "$MAC" ] && timeout 5 bluetoothctl devices Paired 2>/dev/null | grep -qi "Xbox Wireless Controller"; then
  echo "== Ja pareado ($MAC): confiando e conectando =="
  echo "    (pressione o botao Xbox no controle se ele estiver desligado)"
  timeout 5 bluetoothctl trust "$MAC" >/dev/null 2>&1 || true
  for _ in 1 2 3 4 5; do
    is_connected "$MAC" && break
    timeout 10 bluetoothctl connect "$MAC" >/dev/null 2>&1 || true
    sleep 2
  done
  if is_connected "$MAC"; then
    echo "OK: conectado."
    verify
    exit 0
  fi
  echo "Nao conectou ainda; entrando no modo scan+pair..."
fi

# 3) Scan interativo + pair assim que o controle aparecer.
#    O bluetoothctl interativo precisa ficar aberto (stdin) para o scan continuar:
#    por isso o coproc com agent on / default-agent / scan on.
echo "== Escaneando por ate ${SCAN_SECONDS}s =="
echo "Agora, no controle:"
echo "  1) pressione o botao Xbox (central) para ligar;"
echo "  2) segure o botao de pareamento na parte superior (ao lado do USB-C)"
echo "     por 3 segundos, ate a luz do Xbox piscar rapido. Depois solte."
coproc BTCTL { bluetoothctl; }
BTCTL_PID=$BTCTL_PID
printf 'agent on\ndefault-agent\nscan on\n' >&"${BTCTL[1]}"

deadline=$((SECONDS + SCAN_SECONDS))
while [ "$SECONDS" -lt "$deadline" ]; do
  MAC=$(find_mac)
  if [ -n "$MAC" ]; then
    echo "Controle encontrado: $MAC"
    timeout 15 bluetoothctl pair "$MAC" 2>&1 | grep -v "^	" || true
    timeout 5 bluetoothctl trust "$MAC" >/dev/null 2>&1 || true
    timeout 10 bluetoothctl connect "$MAC" >/dev/null 2>&1 || true
    if is_connected "$MAC"; then
      echo "OK: pareado e conectado."
      cleanup
      trap - EXIT
      verify
      exit 0
    fi
    echo "Ainda nao conectou, tentando de novo..."
  fi
  sleep 3
done

cleanup
trap - EXIT
MAC=$(find_mac)
[ -n "$MAC" ] && verify
echo
echo "FALHOU: nenhum Xbox Wireless Controller conectado."
echo "Confira: controle ligado? luz piscando rapido (modo pareamento)?"
echo "Alternativa: cabo USB-C do controle ate o PC (dispensa pareamento)."
echo "Se aparecer 'org.bluez.Error.InProgress': feche bluetoothctl travados"
echo "e rode: sudo systemctl restart bluetooth"
exit 1
