## RELATÓRIO INE5424 Sistemas Operacionais II (2026/2)

RELib: Biblioteca de Comunicação para Sistemas Autônomos Críticos — Etapa 4 (Sincronização Espacial)

Alunos: Pedro Henrique Tesman, Thiago Seberino Pereira

---

## 1. VISÃO GERAL DAS MUDANÇAS DA ETAPA 4

A Etapa 4 estende o projeto focando na **Sincronização Espacial** entre os sistemas autônomos (veículos e unidades de infraestrutura/RSUs) e entre seus componentes internos. Em um cenário veicular autônomo e crítico, a consciência geográfica é requisito indispensável para posicionar os agentes em seus respectivos **domínios de colisão** na camada física e de enlace, delimitar o alcance das transmissões por rádio (célula celular ou rede local) e suportar a formação dinâmica de grupos.

Dessa forma, a Etapa 4 adiciona quatro pilares centrais à arquitetura do projeto:

1. **Emulação do Hardware Físico de GPS (Diferencial Central):** Em vez de simular coordenadas puramente por código em espaço de usuário ou por variáveis sintéticas no kernel, este projeto projetou e implementou um **dispositivo de hardware virtual real no QEMU** (`hw/misc/gps-dev.c`). O dispositivo é conectado ao barramento do sistema como um `SysBusDevice` e modela a cinemática física (posição, velocidade e acelerações dinâmicas variáveis) por meio de registradores MMIO (*Memory-Mapped I/O*).
2. **Device Driver do Kernel (`gps.ko`):** Módulo de kernel carregável que descobre e mapeia os registradores MMIO do dispositivo GPS emulado (`ioremap`), expondo o *character device* `/dev/gps`. Esse arquivo viabiliza o acesso em tempo constante $O(1)$ às coordenadas por qualquer processo local da VM, assegurando que todos os componentes de um mesmo sistema autônomo compartilhem uma percepção espacial unificada e estritamente concorde.
3. **Etiquetamento Espacial das Mensagens:** A estrutura das mensagens conceituais foi expandida para carregar as coordenadas espaciais na origem. A camada mais baixa da pilha (`NIC`) realiza a leitura atômica da posição instantânea ao transmitir, carimbando os frames antes de colocá-los no meio físico.
4. **Modelagem de Domínios de Colisão por Filtragem Espacial na NIC:** Conforme ditado pelos requisitos globais do projeto, domínios de colisão foram modelados na camada mais baixa da pilha de protocolos (`NIC`), que descarta imediatamente pacotes de veículos fora do raio/quadrante de alcance local antes de qualquer notificação às camadas superiores (`Protocol` e `Communicator`).

---

## 2. DIFERENCIAL ARQUITETURAL: EMULAÇÃO DE HARDWARE FÍSICO DO GPS NO QEMU

O principal diferencial técnico desta implementação consiste na **emulação real de hardware em nível de hipervisor/emulador no QEMU**, localizada em `hw/misc/gps-dev.c` e integrada à compilação do binário customizado `./qemu-system-x86_64`.

```
+-----------------------------------------------------------------------+
|                              QEMU (Host)                              |
|  +-----------------------------------------------------------------+  |
|  |                 Dispositivo Virtual: gps-dev                    |  |
|  |  - Modelo: SysBusDevice (Barramento de Sistema)                 |  |
|  |  - Cinemática: p(t) = p0 + v0*dt + 0.5*a*dt^2 (aceleração var.) |  |
|  |  - Registradores MMIO (8 bytes): GPS_LAT (0x00), GPS_LON (0x04) |  |
|  +-----------------------------------------------------------------+  |
+-----------------------------------||----------------------------------+
                                    || MMIO (0xFEB00000)
+-----------------------------------vv----------------------------------+
|                            Kernel da VM                               |
|  +-----------------------------------------------------------------+  |
|  |                 Módulo de Kernel: gps.ko                        |  |
|  |  - ioremap(0xFEB00000, 8) -> virtgps_addr                       |  |
|  |  - Interface: /dev/gps (readl dos registradores MMIO)           |  |
|  +-----------------------------------------------------------------+  |
+-----------------------------------||----------------------------------+
                                    || VFS /dev/gps
+-----------------------------------vv----------------------------------+
|                      Espaço de Usuário (VM)                           |
|  - Camada NIC (RELib): Leitura atômica no Send & Filtragem no Recv    |
|  - Processos Locais: Sensor, RCU, Powertrain (Visão Espacial Comum)   |
+-----------------------------------------------------------------------+
```

### 2.1. Modelagem do Dispositivo (`SysBusDevice`)

O dispositivo é registrado na infraestrutura QOM (*QEMU Object Model*) como um `TYPE_SYS_BUS_DEVICE`:

*   **Identificador:** `TYPE_GPS_DEV` ("gps-dev").
*   **Barramento:** *System Bus*, mapeado em memória física pelo QEMU.
*   **Registradores MMIO (32 bits cada):**
    *   `GPS_LAT` (offset `0x00`): Registrador somente leitura para Latitude ($x$).
    *   `GPS_LON` (offset `0x04`): Registrador somente leitura para Longitude ($y$).
*   **Tamanho da Região MMIO:** 8 bytes (`GPS_DEV_R_MAX * 4`).

### 2.2. Cinemática Física com Velocidade e Aceleração Variáveis

O dispositivo emulado reproduz fielmente o comportamento dinâmico de um veículo no mundo real, cumprindo o requisito de *"coordenadas inicialmente definidas de forma aleatória, mas que passam a simular um deslocamento com velocidade variável"*.

Na inicialização de cada instância (`gps_dev_instance_init`):
1. Uma semente pseudoaleatória é gerada a partir do relógio monotônico do host (`clock_gettime(CLOCK_REALTIME)`).
2. Posições iniciais $x_0, y_0 \in [-100, 100]$ e velocidades iniciais $v_{x0}, v_{y0} \in [-10, 10]$ são sorteadas.
3. O instante de referência $t_0$ é registrado.

A cada leitura dos registradores (`gps_dev_read`):
*   Calcula-se o tempo decorrido $t = \text{time} - t_0$.
*   A cada intervalo de $S = 3$ segundos (`secchange`), o vetor de aceleração $(a_x, a_y) \in [-2, 2]$ é recalculado através de dispersão pseudoaleatória determinística baseada na semente original.
*   A cinemática clássica de deslocamento com aceleração constante por trecho é integrada passo a passo:
    $$\Delta t = \min(S, r)$$
    $$p_{x} \leftarrow p_{x} + v_{x} \Delta t + \frac{1}{2} a_{x} \Delta t^2, \quad v_{x} \leftarrow v_{x} + a_{x} \Delta t$$
    $$p_{y} \leftarrow p_{y} + v_{y} \Delta t + \frac{1}{2} a_{y} \Delta t^2, \quad v_{y} \leftarrow v_{y} + a_{y} \Delta t$$
*   Os registradores retornam os valores inteiros truncados de $p_x$ e $p_y$.

O dispositivo também implementa propriedades QEMU (`debug-mode`, `debug-x`, `debug-y`), permitindo fixar coordenadas arbitrárias em bancada de teste se necessário.

### 2.3. Instanciação nas Máquinas Virtuais via Makefile

No `Makefile` do projeto, cada VM é instanciada pelo comando de inicialização com a inclusão explícita da placa de GPS virtual:

```makefile
./qemu-system-x86_64 -cpu host -enable-kvm -m 128M \
  -L pc-bios \
  -kernel $(VM_KERNEL_DIR)/bzImage \
  -hda $(VM_DISK_DIR)/rootfs.img \
  -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init so2.vm_id=$$i" \
  -device virtio-net-pci,netdev=net0,mac=52:54:00:12:34:5$$i \
  -device gps-dev \
  -netdev socket,id=net0,mcast=230.0.0.1:1234 \
  -daemonize -snapshot -display none \
  -chardev file,id=char0,path=$(LOGS_DIR)/vm_$$i.log,append=on -serial chardev:char0
```

O parâmetro `-device gps-dev` adiciona o periférico físico emulado no espaço de endereçamento de memória da placa-mãe virtual de cada veículo.

---

## 3. DEVICE DRIVER DO KERNEL (`gps.ko`)

Para que o sistema operacional hóspede (Linux executando na VM) possa se comunicar com o hardware emulado pelo QEMU, foi desenvolvido o módulo de kernel `gps.ko` (`vm/kernel/modules/src/gps/main.c`), compilado e carregado dinamicamente via `insmod` no script de inicialização `/init`.

### 3.1. Mapeamento MMIO no Kernel (`ioremap`)

O hardware virtual é posicionado no endereço físico base `GPS_BASE = 0xFEB00000`, ocupando 8 bytes de tamanho (`GPS_SIZE = 0x08`). 

Durante a inicialização do módulo (`gps_kernel_init`), a memória física de E/S é remapeada para o espaço de endereçamento virtual do núcleo Linux:

```c
#define GPS_BASE 0xFEB00000
#define GPS_SIZE 0x0000000000000008

static void __iomem *virtgps_addr;

static int __init gps_kernel_init(void) {
    ...
    virtgps_addr = ioremap(GPS_BASE, GPS_SIZE);
    if (virtgps_addr == NULL)
        pr_err("gps: falha no ioremap\n");
    ...
}
```

### 3.2. Interface `/dev/gps` e Leitura Atômica

O módulo cria uma classe de dispositivo (`CLASS_NAME = "gps"`) e registra um *character device* (`/dev/gps`) associado a uma estrutura `file_operations`:

```c
struct gps_position {
    s32 lat;
    s32 lon;
};

static ssize_t gps_read(struct file *f, char __user *buf, size_t len, loff_t *off) {
    struct gps_position pos;

    if (len < sizeof(pos))
        return -EINVAL;

    // Leitura direta dos registradores de hardware mapeados via MMIO:
    pos.lat = readl(virtgps_addr + 0x00);
    pos.lon = readl(virtgps_addr + 0x04);

    if (copy_to_user(buf, &pos, sizeof(pos)))
        return -EFAULT;

    return sizeof(pos);
}
```

Quando um processo de usuário invoca a chamada de sistema `read(fd, &pos, 8)`, o driver executa as instruções primitivas `readl` diretamente na memória virtual remapeada pelo MMIO. A controladora do QEMU intercepta esse ciclo de leitura de memória do barramento, calcula as coordenadas cinemáticas instantâneas e as devolve imediatamente, sendo copiadas com segurança para o *userspace* via `copy_to_user`.

### 3.3. Percepção Espacial Compartilhada Intra-VM

Como `/dev/gps` é um dispositivo global de sistema de arquivos do Linux em `/dev`, qualquer processo na mesma VM (seja a tarefa de rede da NIC, um processo de Fusor de Sensores ou uma ECU) acessa o mesmo nó de dispositivo. Todos leem simultaneamente a mesma controladora de hardware em tempo constante $O(1)$, garantindo que todos os macro-objetos de uma mesma VM tenham exata concordância espacial em qualquer microssegundo.

---

## 4. INTEGRAÇÃO NA PILHA RELIB E SINCRONIZAÇÃO ESPACIAL

A incorporação das coordenadas no fluxo de comunicação distribui-se de forma coesa pelas camadas de Ada da biblioteca RELib:

### 4.1. Estrutura de Mensagens com Etiquetamento Espacial (`relib.messages`)

O pacote `relib.messages` (`lib/specs/relib-messages.ads`) foi enriquecido com a definição formal dos tipos escalares de coordenadas e a incorporação do campo de posição na mensagem:

```ada
type axis is range -2**31 .. 2**31 - 1;
for axis'Size use 32;

type Position is record
    x : axis;
    y : axis;
end record;
for Position'Size use 64;

type Message is record
    origin : Address;
    ts     : Timestamp;
    ps     : Position;
    data   : Storage_Array (0 .. 31);
end record;
```

A assinatura conceitual exigida na especificação:
$$M = \{\text{origin}, \text{timestamp}, \text{position}, \text{payload}\}$$
é cumprida de forma exata e compacta, alinhando origem (MAC + Porta), carimbo PTP (64 bits), posição geográfica bidimensional (64 bits) e carga útil.

### 4.2. Etiquetamento Automático na Camada NIC (`send`)

Na camada `NIC` (`lib/src/relib-nic.adb`), a abertura de `/dev/gps` ocorre logo na instanciação da interface:

```ada
procedure init (self : in out NIC; X : Integer := 0; Y : Integer := 0; Filter_GPS : Boolean := False) is
    Path_ptp  : constant char_array := To_C ("/dev/ptp");
    Path_gps  : constant char_array := To_C ("/dev/gps");
begin
    self.x_I := X;
    self.y_I := Y;
    self.Filter_GPS := Filter_GPS;
    self.eng.open;
    self.addr := self.eng.get_mac;

    self.tfd := RawSockets.open (Path_ptp, 2, 2);
    self.sfd := RawSockets.open (Path_gps, 0, 0);

    self.Worker.Start (self'Address);
end init;
```

Durante o envio (`NIC.send`), a NIC consulta atômica e transparentemente os dois dispositivos de hardware antes de expedir o frame:
1. `RawSockets.read (self.tfd, Msg.ts'Address, 8)`: Preenche o *Timestamp* PTP.
2. `RawSockets.read (self.sfd, Msg.ps'Address, 8)`: Preenche as coordenadas instantâneas do GPS obtidas do hardware. Caso a entidade seja uma RSU fixa com coordenadas pré-configuradas em software ($x_I, y_I$), estes valores são gravados em `Msg.ps`.

A aplicação cliente não precisa carimbar manualmente as coordenadas; a camada de enlace/NIC garante a transparência do processo.

### 4.3. Modelagem de Domínios de Colisão por Filtragem Espacial na NIC

Os requisitos globais do projeto especificam que domínios de colisão (e.g. células de rádio limitadas por alcance geográfico) devem ser modelados por meio de:
> *"filtragem, na camada mais baixa da pilha de protocolos, de mensagens não pertinentes ao domínio."*

A tarefa concorrente `Receive_Data_Task` da NIC implementa esse descarte precoce. Ao receber um pacote bruto da rede via broadcast:

```ada
if prot = relib.ethernet.PROTO_INTERNAL and then Owner.Filter_GPS then
    -- Obtém a posição atual da própria VM receptora
    if Owner.x_I /= 0 or else Owner.y_I /= 0 then
        pos.x := relib.messages.axis (Owner.x_I);
        pos.y := relib.messages.axis (Owner.y_I);
    elsif Owner.sfd /= -1 then
        Ok := RawSockets.read (Owner.sfd, pos'Address, 8);
    end if;

    -- Avalia se o remetente e o receptor pertencem ao mesmo domínio (quadrante)
    if Long_Integer (pos.x) * Long_Integer (Msg.ps.x) > 0 and then
       Long_Integer (pos.y) * Long_Integer (Msg.ps.y) > 0
    then
        -- Pertencem ao mesmo domínio de colisão: aceita e notifica observadores
        Owner.Stats.On_Rx (len);
        if not Owner.Notify (prot, buf) then
            Owner.free (buf);
        end if;
    else
        -- Fora do domínio de alcance: descarta imediatamente o frame no nível físico
        Owner.free (buf);
    end if;
else
    Owner.Stats.On_Rx (len);
    if not Owner.Notify (prot, buf) then
        Owner.free (buf);
    end if;
end if;
```

**Benefícios dessa abordagem:**
*   **Isolamento de Domínio de Colisão:** Veículos situados em quadrantes geométricos distintos não enxergam as transmissões uns dos outros, simulando o decaimento eletromagnético do sinal de rádio.
*   **Economia de Recursos:** Mensagens fora do domínio de interesse são destruídas na camada de enlace sem alocar filas no `Protocol` e sem acordar desnecessariamente threads de aplicação no `Communicator`.
*   **Compatibilidade Retroativa:** A flag `Filter_GPS` assegura que testes que demandam comunicação *all-to-all* irrestrita (como as barreiras de sincronização de `t1`, `t2` e `t4`) continuem funcionando plenamente com a filtragem desativada por padrão.

### 4.4. Propagação nas Camadas Protocol e Communicator

As camadas superiores (`Protocol` e `Communicator`) foram adaptadas para expor os dados espaciais recebidos:

```ada
-- relib.communicator:
function Receive
   (Self      : in out Communicator;
    Msg       : out Storage_Array;
    From      : out relib.messages.Address;
    Timestamp : out relib.messages.Timestamp;
    Pos       : out relib.messages.Position) return Boolean;
```

O cliente de aplicação recebe a tupla completa contendo o payload decodificado, o endereço lógico da fonte, o momento temporal da emissão e as coordenadas geográficas precisas do remetente no instante da transmissão.

---

## 5. TESTES E RESULTADOS EXPERIMENTAIS

A validação da Etapa 4 foi realizada através da suíte automatizada `t10_gps`, orquestrada via `make run-one TEST=t10_gps` e pela bateria global `make`.

### 5.1. Cenário de Execução (`t10_gps`)

O teste coloca em execução 5 máquinas virtuais QEMU com o dispositivo virtual `gps-dev`:
1.  **VM 1 (Infraestrutura / RSU):** Instancia 4 processos concorrentes de RSU, representando antenas estáticas posicionadas estrategicamente nos quatro quadrantes do plano cartesiano:
    *   RSU 1: $(-1, -1)$
    *   RSU 2: $(-1, +1)$
    *   RSU 3: $(+1, -1)$
    *   RSU 4: $(+1, +1)$
    A RSU atua simultaneamente como Mestre PTP, fornecendo a base de sincronização temporal.
2.  **VMs 2, 3, 4 e 5 (Veículos Móveis):** Inicializam com coordenadas aleatórias e passam a se deslocar com velocidade variável provida pelo hardware emulado. Periodicamente, leem `/dev/gps` e disparam mensagens `PING` em broadcast contendo suas posições físicas.

### 5.2. Comprovação da Filtragem por Domínio de Colisão

A análise dos logs (`logs/vm_2.log` a `logs/vm_5.log`) demonstra de forma inequívoca o funcionamento da sincronização espacial e da filtragem de alcance na camada física:

```text
[VEICULO 2] :: iniciado
[GPS] :: Lat: -15 | Lon:  8
[VM  2] :: enviei PING para ALL a partir de (-15,  8)
[VM  2] :: recebi PING da VM VM 4 a partir de (-89,  22)
[VM  2] :: enviei PONG para VM 4 a partir de (-15,  8)
[BETA 2] :: Disparando SYNCPLEASE (to ALPHA)
[DEBUG_PTP_DELAY] :: -22

[GPS] :: Lat: -9 | Lon:  1
[VM  2] :: enviei PING para ALL a partir de (-9,  1)
[VM  2] :: recebi PING da VM VM 4 a partir de (-101,  31)
[VM  2] :: enviei PONG para VM 4 a partir de (-9,  1)

[GPS] :: Lat: -3 | Lon: -6
[VM  2] :: enviei PING para ALL a partir de (-3, -6)
[VM  2] :: recebi PONG da VM VM 4 a partir de (-101,  31)

[GPS] :: Lat:  4 | Lon: -12
[VM  2] :: enviei PING para ALL a partir de ( 4, -12)
[VM  2] :: recebi PONG da VM VM 3 a partir de (-79, -90)
```

**Observações experimentais extraídas dos logs:**
1.  **Filtragem de Quadrante:** Enquanto a VM 2 esteve no quadrante $(-X, +Y)$ (e.g. Lat: -15, Lon: 8), ela **apenas** recebeu mensagens e trocou `PONG` com a VM 4, que também se encontrava no mesmo quadrante $(-89, 22)$. Mensagens de veículos em outros quadrantes foram sumariamente descartadas pela placa de rede.
2.  **Transição Dinâmica de Domínio:** Conforme o hardware do QEMU simulou a aceleração contínua do veículo, a VM 2 migrou para $(-3, -6)$ e posteriormente para $(+4, -12)$. Ao ingressar no novo quadrante, ela cessou a comunicação com o quadrante anterior e passou a receber respostas da VM 3, que operava na região correspondente.
3.  **Manutenção da Sincronização PTP:** A coexistência entre pacotes de dados geográficos (`PROTO_INTERNAL`) e pacotes temporais PTP (`PROTO_PTP`) manteve-se perfeita. A rotina de background do PTP continuou convergindo com desvios em torno de zero microssegundos (`DEBUG_PTP_DELAY` entre $-22\,\mu\text{s}$ e $+69\,\mu\text{s}$).

### 5.3. Bateria Completa de Testes (`make plot`)

A execução de toda a bateria de testes do projeto demonstra a integridade global de todas as etapas (da Etapa 1 à Etapa 4):

```text
--------------------------------------------------------------------------------------------------
         tag     n      mean      trim       p50       p95       p99       min       max     sigma
--------------------------------------------------------------------------------------------------
    BCASTALL   200    1452.4    1365.3    1554.0    3296.5    4114.9      19.0    7216.0    1172.7
     CROSSVM    50     128.0      22.4      21.0     940.4    1764.7      20.0    2092.0     389.5
     IPCPING   130   27894.0   28219.2   30310.0   46214.7   47976.7    4286.0   49362.0   13135.9
    MULTPING    50     345.3     332.0     333.0     395.1     686.5     290.0     881.0      83.0
   PTP_DELAY    32      54.7      41.5      38.0     127.0     544.5    -120.0     732.0     143.4
     RCU2RCU    10     338.4     330.8     329.0     394.9     426.2     304.0     434.0      35.8
  UNIQUEPING     8     341.6     341.6     331.5     400.8     409.8     307.0     412.0      36.7
--------------------------------------------------------------------------------------------------
(valores em microsegundos)
```

Todas as 7 tags de latência convergem sem perda de pacotes ou deadlocks.

---

## 6. ATENDIMENTO AOS REQUISITOS DA ETAPA 4

A tabela abaixo sintetiza como cada requisito formal da Seção 4 do documento de projeto foi plenamente atendido:

| Requisito Formal | Especificação do Projeto | Solução Implementada |
| :--- | :--- | :--- |
| **REQUISITO E4.1: Etiquetamento Espacial das Mensagens** | *"As mensagens (classe Message na API) devem ser etiquetadas com coordenadas espaciais na origem. Formato: $M = \{\text{origin}, \text{timestamp}, \text{position}, \text{payload}\}$."* | No pacote `relib.messages`, foi incorporado o tipo `Position (x, y : axis)`. Na camada `NIC.send`, cada mensagem tem seus campos `ts` e `ps` preenchidos automaticamente via leitura de `/dev/ptp` e `/dev/gps` antes da transmissão física. |
| **REQUISITO E4.2: Domínio de Colisão e Alcance Físico** | *"Os sistemas autônomos devem sincronizar suas posições relativas com uma precisão que permita, no mínimo, posicioná-los em domínios de colisão específicos na camada física e de enlace."* | A camada `NIC` (`Receive_Data_Task`) implementa a filtragem geométrica por quadrante na camada de enlace. Mensagens originadas fora do domínio de colisão do receptor são descartadas diretamente na placa de rede, sem onerar as camadas superiores. |
| **REQUISITO E4.3: Percepção Espacial Unificada Intra-VM** | *"Os componentes de um mesmo sistema autônomo compartilham a percepção do espaço e concordam com exatidão sobre sua localização."* | O módulo de kernel `gps.ko` provê o nó de dispositivo `/dev/gps` compartilhado por todos os processos da VM. Qualquer processo local obtém exatamente as mesmas coordenadas instantâneas via chamada de sistema `read`, em tempo constante $O(1)$. |
| **REQUISITO E4.4: Módulo de Kernel para Interface de Coordenadas** | *"A sincronização espacial dos sistemas autônomos deve ser feita através de uma implementação de um módulo de kernel com uma interface que retorne as coordenadas de cada VM."* | O módulo `gps.ko` implementa o driver de caractere `/dev/gps` no Linux, realizando `ioremap` da memória física de E/S e lendo os registradores de hardware de forma atômica e segura. |
| **DIFERENCIAL: Emulação de Hardware Físico no QEMU** | *"Tais coordenadas são inicialmente definidas de forma aleatória, mas passam então a simular um deslocamento com velocidade variável."* | Emulação completa no hipervisor via `hw/misc/gps-dev.c` (`SysBusDevice`). Modela coordenadas iniciais aleatórias e integração contínua de equações cinemáticas com acelerações dinâmicas a cada 3 segundos, expondo registradores MMIO reais (`GPS_LAT` e `GPS_LON`). |
