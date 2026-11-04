# RELib — Biblioteca de Comunicação Confiável para Sistemas Autônomos Críticos

[![Language](https://img.shields.io/badge/language-Ada%202022-blue)]()
[![License](https://img.shields.io/badge/license-GPL--3.0-green)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-Linux%20x86__64-lightgrey)]()

Biblioteca de comunicação de rede para sistemas autônomos críticos, implementada em **Ada 2022 (GNAT)**.
Projeto desenvolvido para a disciplina **INE5424 — Sistemas Operacionais II (2026/2)** da UFSC.

**Autores:** Pedro Henrique Tesman · Thiago Seberino Pereira

---

## Visão Geral

A RELib fornece uma pilha de comunicação confiável voltada para cenários de **veículos autônomos conectados em rede**.
Cada veículo é representado por uma VM QEMU e cada componente do veículo (sensor, powertrain, ECU, etc.) por um processo POSIX.

A biblioteca suporta dois meios de transporte, ambos transparentes para o código da aplicação:

| Meio | Classe | Escopo |
|---|---|---|
| **Rede Ethernet** (raw sockets `AF_PACKET`) | `NetEngine` | Comunicação **inter-VM** (entre veículos) |
| **Memória compartilhada** (System V IPC) | `IPCEngine` | Comunicação **intra-VM** (entre componentes) |

Adicionalmente, a biblioteca provê um **mecanismo de Sincronização PTP (IEEE 1588)** assíncrono para os relógios das VMs, gerido via raw sockets e apoiado por um módulo de kernel (`ptp.ko`) customizado.

A API é unificada: o mesmo par `Comm.Send` / `Comm.Receive` funciona sobre qualquer Engine — basta trocar o ponteiro na inicialização.

---

## Arquitetura

A pilha é organizada em 4 camadas, da mais baixa para a mais alta:

```
Communicator   ← ponto final usado pelo código cliente (bloqueia em Receive)
│   é um Concurrent_Observer<FrameBuffer_Access, Port>
▼
Protocol       ← multiplexa por Port; escreve/lê o cabeçalho de protocolo
│   é um Conditional_Data_Observer
▼
NIC            ← pool fixo de FrameBuffer; endereço MAC; Observer/Observed
│   usa internamente
▼
Engine         ← classe abstrata com duas implementações concretas:
│
├── NetEngine     (raw socket AF_PACKET, comunicação inter-VM)
└── IPCEngine     (memória compartilhada System V, comunicação intra-VM)
```

Todas as interfaces assíncronas entre camadas são gerenciadas pela biblioteca genérica **obslib**, que implementa o padrão **Observer/Observed** em duas variantes (síncrona e concorrente).

### Diagrama de Fluxo de Dados

```
┌─────────────────────── VM 1 ───────────────────────┐     ┌─── VM 2 ───┐
│                                                    │     │            │
│  Sensor ──(IPC)──▶ RCU ──(NetEngine)──────────────────▶ RCU ──(IPC)──▶ Sensor
│                     ▲                              │     │  │         │
│                     └──(IPC)── Powertrain          │     │  └─ ...    │
└────────────────────────────────────────────────────┘     └────────────┘
```

---

## Estrutura do Repositório

```
.
├── lib/
│   ├── specs/              # Especificações Ada (.ads)
│   │   ├── relib.ads                   # Pacote raiz
│   │   ├── relib-engine.ads            # Engine (classe abstrata)
│   │   ├── relib-engine-netengine.ads  # NetEngine (raw sockets)
│   │   ├── relib-engine-ipcengine.ads  # IPCEngine (shared memory)
│   │   ├── relib-nic.ads              # NIC (pool de buffers, task Rx)
│   │   ├── relib-protocol.ads         # Protocol (multiplexação por Port)
│   │   ├── relib-communicator.ads     # Communicator (API pública)
│   │   ├── relib-ethernet.ads         # Tipos Ethernet (MAC, Frame, etc.)
│   │   ├── relib-message.ads          # Tipo Message (payload 30 bytes)
│   │   ├── obslib.ads                 # Observer/Observed (genérico)
│   │   ├── obslib-observer.ads        # Observer (fila bloqueante)
│   │   ├── obslib-observed.ads        # Observed (tabela de observers)
│   │   ├── rawsockets.ads            # Bindings POSIX (sockets, epoll)
│   │   └── ipc.ads                   # Bindings System V IPC
│   └── src/                # Implementações Ada (.adb)
│       ├── relib-engine-netengine.adb
│       ├── relib-engine-ipcengine.adb
│       ├── relib-nic.adb
│       ├── relib-protocol.adb
│       ├── relib-communicator.adb
│       ├── obslib-observer.adb
│       └── obslib-observed.adb
├── vm/
│   ├── src/                # Programas de teste (t1..t7)
│   │   ├── t1/             # MULTPING  — anel de pings entre 5 VMs
│   │   ├── t2/             # UNIQUEPING — ping único isolado (50 repetições)
│   │   ├── t3/             # IPC funcional (3 processos)
│   │   ├── t4/             # RCU2RCU — ping direto entre 2 VMs
│   │   ├── t5/             # IPCPING — 5 processos com latência
│   │   ├── t6/             # CROSSVM — cross-VM via bridge RCU
│   │   ├── t7/             # BCASTALL — broadcast para todos os veículos
│   │   ├── t8/             # Legado de testes da PTP FSM
│   │   └── t9_ptp_test/    # Sincronização temporal (Daemon Mestre/Escravo PTP)
│   ├── kernel/             # Kernel Linux (bzImage) para as VMs
│   │   └── modules/        # Módulos de Kernel
│   │       ├── ptp.ko      # Relógio lógico via dispositivo /dev/ptp
│   │       └── src/        # Fonte do módulo ptp.ko
│   └── disk/               # Imagem de disco (rootfs.img)
├── scripts/
│   ├── install-app.sh      # Instala binário no rootfs da VM
│   ├── plot-latency.py     # Gera gráficos de latência (boxplot, CDF, histograma)
│   └── requirements.txt    # Dependências Python (matplotlib)
├── doc/
│   ├── r1.md               # Relatório da Etapa 1
│   ├── r2.md               # Relatório da Etapa 2
│   ├── latency_boxplot.png # Boxplot de RTT por teste
│   ├── latency_cdf.png     # CDF de RTT por teste
│   └── latency_hist.png    # Histogramas de RTT por teste
├── logs/                   # Logs de saída das VMs (gerados em runtime)
├── build/                  # Artefatos de compilação
├── relib.gpr               # Projeto GNAT (biblioteca estática)
├── Makefile                # Build, execução de testes e geração de plots
└── LICENSE                 # GNU GPL v3
```

---

## Pré-requisitos

| Dependência | Descrição |
|---|---|
| **GNAT** (GCC Ada) | Compilador Ada 2022 com `gprbuild` |
| **QEMU** (`qemu-system-x86_64`) | Emulador para as VMs dos veículos |
| **KVM** | Aceleração de hardware (módulo `kvm` carregado) |
| **Python 3** + `matplotlib` | Geração dos gráficos de latência |
| **Linux x86_64** | Kernel com suporte a `AF_PACKET`, `epoll`, `eventfd`, System V IPC |

### Instalação (Arch linux)

```bash
sudo pacman -Syu qemu-full

yay -S gprbuild-bootstrap
yay -S xmlada
yay -S gprbuild

sudo  pacman -S gcc-ada
```

### (Gentoo linux)
Para instalar o compilador, é possível adicionar a flag ```ada``` para o gcc do sistema e recompilar. Entretanto, esse processo é demorado por exigir a recompilação dele com potenciais conflitos, além de instalar uma versão não tão nova (embora suficiente). Para um teste rápido pode ser mais oportuno baixar e adicionar o binário do compilador no PATH do sistema localmente.
Adicione a flag ```ada``` para ```system-devel/gcc```.

```bash
sudo emerge --ask --oneshot --changed-use sys-devel/gcc
sudo emerge --ask dev-ada/gprbuild
```
Adicione a flag ```qemu_softmmu_targets_x86_64``` para ```app-emulation/qemu```.

```bash
sudo emerge -a qemu
```
### (Fedora)
```
sudo dnf install @virtualization
sudo dnf install gcc-gnat gprbuild
```

### (Outros)
Para outras distribuições, verifique seus gerenciadores de pacotes. No caso do Debian e derivados, o pacote disponível é muito antigo e incompatível com o projeto. Recomenda-se usar o Alire (sudo apt install alire), gerenciador de dependencias da Adacore, e instalar um compilador mais recente (preferencialmetne 16.x) ou baixar diretamente o compilador do github da Adacore e adicionar ao PATH do sistema, localmente. 

---

## Uso

### Build e execução completa (todos os testes)

```bash
make
```

Esse comando:
1. Limpa logs anteriores
2. Compila e executa os 7 testes (`t1`..`t7`) em sequência, cada um em 5 VMs QEMU
3. Gera gráficos de latência em `doc/`

### Executar um teste específico

```bash
make run-one TEST=t1
```

### Listar testes disponíveis

```bash
make list-tests
```

### Apenas gerar gráficos (após execução)

```bash
make plot
```

### Gerenciar VMs manualmente

```bash
make up-vms             # Inicia 5 VMs (padrão)
make up-vms NUM_VMS=3   # Inicia N VMs
make up-vm              # Inicia 1 VM interativa (nographic)
make stop-vms           # Encerra todas as VMs
```

---

## Testes

### Inter-VM (NetEngine — raw sockets Ethernet)

| Teste | Descrição | VMs |
|---|---|---|
| **t1** — MULTPING | Anel de pings entre VMs, 10 pings por rodada | 5 |
| **t2** — UNIQUEPING | Ping único por rodada, 50 repetições do anel | 5 |
| **t4** — RCU2RCU | Ping direto ponto-a-ponto entre 2 VMs | 2 |

### Intra-VM (IPCEngine — memória compartilhada)

| Teste | Descrição | Processos |
|---|---|---|
| **t3** — IPC Funcional | Validação PING/PONG/DONE com 3 processos | 3 |
| **t5** — IPCPING | All-to-all com medição de latência | 5 |

### Integração (NetEngine + IPCEngine via Bridge RCU)

| Teste | Descrição | VMs × Processos |
|---|---|---|
| **t6** — CROSSVM | Sensor↔Sensor entre 2 VMs via bridge RCU | 2 × 2 |
| **t7** — BCASTALL | Broadcast de VM 1 para todas as outras 4 VMs | 5 × 2 |

### Sincronização Temporal (PTP IEEE 1588)

| Teste | Descrição | VMs |
|---|---|---|
| **t9_ptp_test** | Handshake PTP entre Mestre e múltiplos Escravos ajustando o Relógio Lógico do SO (módulo `/dev/ptp`) | 5 |

---

## Resultados de Latência

Resultados obtidos com 5 VMs QEMU + KVM habilitado (host Linux x86_64):

| Tag | n | Média (μs) | Mediana (μs) | p95 (μs) | p99 (μs) | Min (μs) | Max (μs) | σ (μs) |
|---|---|---|---|---|---|---|---|---|
| MULTPING | 50 | 54.9 | 16.0 | 224.5 | 284.1 | 10.0 | 312.0 | 82.0 |
| UNIQUEPING | 125 | 52.7 | 14.0 | 215.2 | 305.3 | 10.0 | 392.0 | 80.4 |
| RCU2RCU | 10 | 199.1 | 172.0 | 307.7 | 327.1 | 154.0 | 332.0 | 60.9 |
| IPCPING | 100 | 23282.7 | 23353.0 | 33850.0 | 35182.3 | 6117.0 | 35511.0 | 6915.3 |
| CROSSVM | 50 | 442.0 | 433.5 | 561.3 | 585.3 | 316.0 | 600.0 | 67.2 |
| BCASTALL | 200 | 1432.1 | 1553.5 | 2435.0 | 2532.5 | 362.0 | 2663.0 | 701.4 |

### Destaques

- **Inter-VM pura** (MULTPING/UNIQUEPING): medianas de ~14–16 μs — rede virtual QEMU com multicast UDP é muito eficiente para Ethernet broadcast
- **Intra-VM** (IPCPING): ~23 ms de média — custo de mutexação via semáforos System V e contenção no ring buffer com 5 processos
- **Cross-VM** (CROSSVM): mediana de ~433 μs — inclui 4 travessias IPC + 2 travessias de rede
- **Broadcast total** (BCASTALL): mediana de ~1.5 ms — broadcast para 4 VMs com coleta de 4 ACKs completos

---

## API — Exemplo de Uso

```ada
with RELib.Communicator; use RELib.Communicator;
with RELib.Message;      use RELib.Message;
with RELib.Protocol;     use RELib.Protocol;

procedure Main is
   Comm       : Communicator;
   Tx_Msg     : Message;
   Rx_Msg     : Message;
   Sender     : RELib.Protocol.Address;
begin
   --  Inicializa o comunicador (cria Engine + NIC + Protocol internamente)
   Comm.Init (Addr => (Paddr => (others => 0), Port_Num => 0));

   --  Envia uma mensagem (broadcast)
   Tx_Msg.Data := (others => 16#42#);
   Comm.Send (Tx_Msg);

   --  Recebe uma mensagem (bloqueante)
   Comm.Receive (Rx_Msg, Sender);

   --  Encerra
   Comm.Close;
end Main;
```

---

## Por que Ada?

- **Tasking nativo**: tasks e protected objects são primitivas da linguagem, sem dependência de `libpthread`
- **Tipagem forte**: discriminantes, faixas e contratos verificados em tempo de compilação
- **Concorrência segura**: o compilador exige que objetos compartilhados sejam `protected types`, eliminando data races por construção
- **Acesso POSIX direto**: bindings próprios (`rawsockets.ads`, `ipc.ads`) usam `Interfaces.C` no mesmo nível de abstração que C/C++

---

## Licença

Este projeto é distribuído sob a [GNU General Public License v3.0](LICENSE).
