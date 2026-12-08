# Xbox Series Controller no Linux (Bluetooth)

Método usado para conectar o **Xbox Wireless Controller** (Series X|S, BLE `045e:0b13`) no Linux via BlueZ/`bluetoothctl`, com script automatizado.

Testado em: **Manjaro (Arch)**, kernel 7.x, `bluetoothd` ativo, módulo `hid_xpadneo` carregado. Controle apareceu como `/dev/input/js0` (handlers `kbd event21 js0`, via `uhid`) e bateria reportada pelo Bluetooth.

## Uso rápido

```bash
./conectar-xbox-series.sh
# janela de scan maior, se precisar:
SCAN_SECONDS=120 ./conectar-xbox-series.sh
```

O script faz, em ordem:

1. Se já estiver **conectado** → só confirma e mostra o status.
2. Se já estiver **pareado** → `trust` + `connect` (com retentativas).
3. Senão → **scan + pair** (detalhes abaixo), pareando assim que o controle aparece.

No fim, verifica `bluetoothctl info`, `/proc/bus/input/devices` e `/dev/input/js*`.

## Método manual (o que o script automatiza)

### 1) Diagnóstico

```bash
uname -a                          # kernel
lsusb | grep -i -E "045e|xbox"    # via cabo USB? (vazio = só Bluetooth)
systemctl status bluetooth        # bluetoothd rodando?
rfkill list bluetooth             # soft/hard blocked = no?
lsmod | grep -i xpadneo           # suporte Xbox (hid_xpadneo)
bluetoothctl show                 # Powered: yes
bluetoothctl devices Paired       # já pareados
bluetoothctl info <MAC>           # Paired/Connected/Trusted?
```

### 2) Ligar Bluetooth e abrir o scan

O detalhe importante: o `bluetoothctl` **interativo precisa ficar aberto** (stdin) para o scan continuar. Se rodar `bluetoothctl scan on` e sair, a descoberta não fica de pé. Entrada com `printf` + `sleep` mantém a sessão aberta:

```bash
bluetoothctl power on
bluetoothctl pairable on

(printf "agent on\ndefault-agent\nscan on\n"; sleep 75; printf "scan off\n"; sleep 2) \
  | timeout 85 bluetoothctl
```

Durante o scan, no controle:

1. Pressione o **botão Xbox** (central) para ligar.
2. Segure o **botão de pareamento** na parte superior (ao lado do USB-C) por **3s**, até a luz **piscar rápido**. Solte.

No log aparece `[NEW] Device <MAC> Xbox Wireless Controller`.

### 3) Parear, confiar e conectar

Pode rodar **em paralelo** ao scan (não precisa esperar os 75s acabarem — a janela de pareamento do controle é curta):

```bash
bluetoothctl pair <MAC>     # "Pairing successful"
bluetoothctl trust <MAC>
bluetoothctl connect <MAC>  # pode demorar/torcer; confirme no info
bluetoothctl info <MAC> | grep -E "Paired|Trusted|Connected|Battery"
```

### 4) Confirmar como joystick

```bash
grep -i -A5 xbox /proc/bus/input/devices   # Handlers=... js0
ls -l /dev/input/js*                       # /dev/input/js0
```

Depois disso, nas próximas vezes basta ligar o controle pelo botão Xbox: ele reconecta sozinho por estar pareado/confiável (`Bonded: yes`).

## Problemas comuns

| Sintoma | Causa / solução |
|---|---|
| `Device <MAC> not available` | Controle desligado ou fora do modo pareamento. Ligue (botão Xbox) e segure o botão de pareamento até piscar rápido. |
| `org.bluez.Error.InProgress` | Um `bluetoothctl connect` anterior ficou travado. Feche processos `bluetoothctl` travados e, se persistir: `sudo systemctl restart bluetooth`. Depois recomece do scan. |
| Controle sumiu da lista de pareados | Pareamento expirou/removido. Refazer o passo 2–3 (pareamento novo, não só `connect`). |
| Pareado, mas não conecta | `bluetoothctl trust <MAC>` + `connect` de novo; controle precisa estar ligado e anunciando (BLE). |
| Conectado no Bluetooth, mas sem `js0` | Confira `grep -i xbox /proc/bus/input/devices` e `lsmod \| grep xpadneo`. Via BLE o kernel cria o joystick por `uhid` (`input34`-like). |
| Nada de Bluetooth funcionar | Alternativa imediata: **cabo USB-C** controle → PC. Dispensa pareamento e funciona na hora. |

## Requisitos

- Linux com **BlueZ** (`bluetoothctl`) e `bluetoothd` ativo
- Kernel recente (suporte a Xbox Series via BLE/`uhid`/xpadneo)
- Opcional: módulo `hid_xpadneo` (recomendado para recursos extras do controle)

## Licença

MIT
