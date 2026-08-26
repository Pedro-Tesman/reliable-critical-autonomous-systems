# RELib — Comunicação em Sistemas Autônomos Críticos

Trabalho da disciplina **INE5424 — Sistemas Operacionais II (2026/2)**, UFSC.

> ⚠️ **Preencher antes de entregar:** nome do grupo, integrantes e matrículas.
> Não tenho essa informação, então deixei um placeholder abaixo — troque antes do commit final.

**Grupo:** _<nome do grupo>_
**Integrantes:**
- _<Nome Completo 1>_ — _<matrícula>_
- _<Nome Completo 2>_ — _<matrícula>_
- _<Nome Completo 3>_ — _<matrícula>_

---

## Sobre o projeto

Biblioteca de comunicação confiável para sistemas autônomos críticos, ambientada no
cenário de veículos autônomos, conforme a [proposta de projeto](./doc/INE5424_-_Projeto_2026-2.pdf)
da disciplina. Cada veículo é modelado como uma VM QEMU conectada por rede virtual privada;
cada componente do veículo (sensor, powertrain, ECU, ...) é um processo POSIX rodando dentro
dessa VM. A comunicação entre veículos usa raw sockets Ethernet (sem IP); a comunicação entre
componentes de um mesmo veículo (etapas futuras) usa memória compartilhada.

### Por que epoll, e não sinais (`SIGIO`)?

A recepção assíncrona de frames (exigida pelo enunciado, "sem protocolos de rendezvous")
poderia ser feita tanto por `SIGIO`/sinais de tempo real quanto por `epoll`. Optamos por
`epoll` rodando numa task dedicada, em vez de instalar um handler de `SIGIO`:

| Critério | `epoll` (Edge-Triggered) | Sinais (`SIGIO`/RT) |
|---|---|---|
| Overhead por pacote | 1 `epoll_wait` + `recv` em loop | `send_sig` + IRQ de agendamento + lock global (`siglock`) |
| Escalabilidade (múltiplas NICs/sockets) | Boa — um `epoll_wait` cobre todos os fds | Ruim — sinais competem pelo mesmo `siglock` do processo |
| Perda de eventos | Não perde — o evento fica na ready list do `epoll` | Pode perder se a fila de sinais estourar (`RLIMIT_SIGPENDING`) |
| Código dentro do "handler" | Task Ada normal — pode alocar, chamar `Text_IO`, o que precisar | Extremamente restrito (contexto de sinal); reforça o problema que já tínhamos com `O_ASYNC`/`SIGIO` matando o processo por falta de handler |
| Integração com múltiplas VMs/NICs simuladas no mesmo processo de teste | Direta — um fd por NIC no mesmo `epoll_wait` | Cada `SIGIO` chega pro processo todo, sem distinguir de qual fd veio sem trabalho extra |

Ou seja: `epoll` resolve com folga o requisito de "eventos de recepção de pacotes pelo kernel
devem ser imediatamente propagados às camadas superiores... assíncrona, sem rendezvous", e o
código que roda ao acordar não tem as restrições de um handler de sinal — pode chamar
diretamente `NIC.Notify` (que aloca buffer do pool, grava dados, percorre a lista de
observadores) sem preocupação de reentrância perigosa.

**Como está configurado** (na task de recepção, uma por NIC):

1. Socket em modo não-bloqueante (`fcntl(fd, F_SETFL, O_NONBLOCK)`) — **sem** `O_ASYNC`/`F_SETOWN`
   (esses eram do caminho por sinal, removidos).
2. Um `epoll_fd` por processo (ou por NIC), com o fd do raw socket registrado em modo
   **Edge-Triggered**: `events = EPOLLIN | EPOLLET`.
3. `epoll_wait(epfd, events, MAX_EVENTS, -1)` com timeout `-1` (bloqueante) — a task dorme até
   ter dado de verdade, sem *polling* ativo gastando CPU à toa.
4. Ao acordar, `recv`/`recvfrom` **em loop até `EAGAIN`/`EWOULDBLOCK`** — essencial em
   Edge-Triggered: se ler só um frame por despertar, sobra frame na fila do socket sem
   notificação futura, e o pool para de receber dados até o próximo frame externo forçar um
   novo evento.
5. Um segundo fd (`eventfd`) registrado no mesmo `epoll` **só para pedir a parada da task**
   (fechar a NIC), nunca para dados de rede — evita ter que matar a task à força.
6. (Opcional, ainda não decidido se vale a pena aqui) `SO_BUSY_POLL` no socket e afinidade de
   CPU (`isolcpus` + `pthread_setaffinity_np`/binding equivalente) para reduzir a latência de
   despertar em cenários de baixíssima latência — like-for-like com o que a Etapa de avaliação
   de desempenho vai medir, mas ainda não aplicado.

### Por que Ada, e não C++?

O enunciado permite "linguagens de programação com um nível de abstração da plataforma
computacional não superior" ao de C++ com libc/POSIX nativo (nota de rodapé 1). Optamos por
**Ada** pelas mesmas razões que o motivam historicamente para software de sistemas críticos:
tipagem forte com faixas/discriminantes verificados em tempo de compilação, tasking e objetos
protegidos nativos da linguagem (sem depender de uma lib externa de threads), e nenhum nível de
abstração acima do que C++/libc ofereceriam — todo acesso a POSIX (raw sockets, `ioctl`,
`fcntl`, sinais) é feito via `Interfaces.C` e bindings próprios (`rawsockets.ads`), da mesma
forma que seria feito em C++.

---

## Arquitetura

A pilha de comunicação segue o padrão **Observer × Observed** do enunciado em toda camada
assíncrona, implementado de forma genérica em `obslib` e reaproveitado por todas as camadas
acima:

```
Communicator            <- ponto final usado pelo código cliente (bloqueia em Receive)
    |  Concurrent_Observer<FrameBuffer_Access, Port>  (fila + semáforo)
    v
Protocol                <- multiplexa por Port; escreve/lê o cabeçalho Src_Port/Dst_Port
    |  Conditional_Data_Observer<FrameBuffer_Access, ProtocolNumber>  (síncrono)
    v
NIC                      <- pool fixo de buffers; alloc/send/free/unmarshal; endereço MAC
    |  usa
    v
Engine                   <- raw socket AF_PACKET (SOCK_RAW), Ethernet puro, sem IP
```

- **`obslib`** — biblioteca genérica de Observer/Observed, em dois sabores: `Conditional_Data_Observer`/`Conditionally_Data_Observed` (síncrono, chamado direto no contexto de quem notifica — pensado para caminhos que futuramente virão de um handler de sinal) e `Concurrent_Observer`/`Concurrent_Observed` (fila protegida + bloqueio, para quem consome de outra thread/task).
- **`relib.ethernet`** — tipos de baixo nível: `Address` (MAC), `Frame` (payload cru de 64 bytes), `FrameBuffer` (frame + metadados de controle do pool).
- **`relib.engine`** — encapsula o raw socket POSIX (`socket`/`bind`/`sendto`/`recvfrom` via `AF_PACKET`), com EtherType fixo próprio (`0x88B5`) para não interferir com tráfego real da rede. A recepção assíncrona é feita com **`epoll`** (não sinais — ver justificativa abaixo), rodando numa task dedicada que acorda a cada frame disponível e alimenta o pool de buffers da NIC.
- **`relib.nic`** — pool fixo de `FrameBuffer` (sem alocação dinâmica no caminho de envio/recepção), endereçamento MAC, e o ponto de entrada do padrão Observer/Observed para quem quiser ser notificado por `ProtocolNumber`.
- **`relib.protocol`** — camada lógica sobre a NIC, endereçando por `Port` (permite múltiplas sessões sobre a mesma NIC física).
- **`relib.communicator`** — ponto final que o código cliente de fato usa: `Send`/`Receive` bloqueante, devolvendo também a origem da mensagem (necessário para poder responder, conforme etapa 2/3 do enunciado).
- **`relib.message`** — payload trocado entre `Communicator`s.

## Estrutura de diretórios

```
.
├── obslib*.ad[bs]           -- biblioteca genérica de Observer/Observed
├── concurrency.ad[bs]       -- semáforo contador (protected object)
├── rawsockets.ads           -- bindings POSIX (AF_PACKET, ioctl, fcntl, sockaddr_ll, ...)
├── relib.ads                -- pacote raiz
├── relib-ethernet.ads       -- tipos de frame/endereço/buffer
├── relib-engine.ad[bs]      -- raw socket (Etapa 1); memória compartilhada (Etapa 2, futuro)
├── relib-nic.ad[bs]         -- NIC (pool de buffers + Observer/Observed por protocolo)
├── relib-protocol.ad[bs]    -- Protocol (endereçamento lógico por Port)
├── relib-communicator.ad[bs]-- Communicator (ponto final bloqueante)
├── relib-message.ads        -- Message (payload trocado)
├── main.adb                 -- demo/teste de integração ponta a ponta
├── doc/                     -- especificações, diagramas e slides das apresentações
│   └── INE5424_-_Projeto_2026-2.pdf
└── Makefile                 -- TODO: ainda não versionado neste snapshot
```

> ⚠️ Não recebi um `Makefile` nem a pasta `doc/` neste momento — o enunciado exige que
> `make`, na raiz do repositório, compile e rode todos os testes de avaliação, e que a pasta
> `doc/` contenha as especificações/diagramas e os slides das apresentações de andamento. Isso
> ainda precisa ser criado/organizado antes da entrega (você comentou que vai cuidar do
> `Makefile`).

## Como compilar e rodar

```sh
make
```

O `make`, uma vez criado, deve compilar tudo com `gnatmake`/`gprbuild` e executar `main.adb`
(ou uma suíte de testes equivalente), imprimindo a latência média observada ao final, conforme
exigido pelo enunciado. **Isso também ainda não está automatizado** — hoje `main.adb` é
executado manualmente com `gnatmake -gnat2012 main.adb && sudo ./main` (precisa de
`CAP_NET_RAW`/root por causa do raw socket).

## Estado atual (Etapa 1 + parte da Etapa 2)

- ✅ NIC com raw socket real (`AF_PACKET`/`SOCK_RAW`), testada com `tcpdump` em `lo`: frame
  sai com MAC de destino broadcast e o EtherType correto (`0x88B5`).
- ✅ Pool fixo de buffers na NIC (`alloc`/`send`/`free`/`unmarshal`), sem alocação dinâmica.
- ✅ `Protocol` multiplexando por `Port` sobre a mesma NIC.
- ✅ `Communicator` com `Send`/`Receive` bloqueante, devolvendo a origem da mensagem.
- ✅ Toda a propagação NIC → Protocol → Communicator passa pelo padrão Observer/Observed.
- 🚧 **Recepção assíncrona em desenvolvimento, migrando de `SIGIO` para `epoll`** (ver seção
  acima). O caminho anterior por `O_ASYNC`/`F_SETOWN`/`SIGIO` chegou a ser testado e
  **derrubava o processo** (ação padrão de `SIGIO` no Linux é terminar, sem handler instalado)
  — confirmado experimentalmente com `tcpdump`. Trocado por uma task com `epoll` Edge-Triggered
  por ser mais robusto e não ter as restrições de um handler de sinal. Ainda falta: socket em
  `O_NONBLOCK`, a task de recepção em si, e a ponte `epoll` → `NIC.Notify`.
- ⏳ Medição automática de latência média (exigida no `make`) ainda não implementada.
- ⏳ Etapa 2 (Engine via memória compartilhada / IPC System V) ainda não iniciada.

## Referências

- [Proposta de projeto (PDF)](./doc/INE5424_-_Projeto_2026-2.pdf)
- IEEE 1588 (Precision Time Protocol) — etapa 3
- IEEE 1451 (Transducer Electronic Data Sheet) — etapa 5
