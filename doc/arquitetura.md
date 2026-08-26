# Arquitetura RELib — Rascunho para Slides

Este documento contém diagramas e bullet points prontos para você copiar e colar nos seus slides de apresentação. 

## Slide 1: Visão Geral da Arquitetura (Diagrama)

Você pode usar ferramentas como o [Mermaid Live Editor](https://mermaid.live/) para exportar esse diagrama como imagem (PNG/SVG) e colar no seu slide, ou usar plugins de Markdown se a sua apresentação suportar.

```mermaid
classDiagram
    class Communicator {
        +Init(Addr: Address)
        +Send(Msg: Message) Boolean
        +Receive(Msg, From) Boolean
    }
    
    class Protocol {
        +Register(Port, Observer)
        +Send(Dst, Port, Data)
    }
    
    class NIC {
        -FrameBuffer_Pool
        -Receive_Data_Task
        +Send(Dst, Prot, Data)
        +Notify(Prot, Buffer)
    }
    
    class Engine {
        -fd : int (Raw Socket)
        -epoll_fd : int
        +send(MAC, Prot, Data)
        +recv() Data
        +wait_for_packet()
    }
    
    class ObserverLib {
        <<Padrão de Projeto>>
        +Concurrent_Observer
        +Conditional_Data_Observer
    }

    Communicator ..> ObserverLib : Implementa
    Protocol ..> ObserverLib : Implementa
    NIC ..> ObserverLib : Notifica

    Communicator --> Protocol : Usa (Portas)
    Protocol --> NIC : Usa (Protocolo 0x88B5)
    NIC --> Engine : Usa (Raw Socket AF_PACKET)
```

---

## Slide 2: Camada Física e Enlace (`relib.engine` e `relib.nic`)

**Engine (O Motor de Baixo Nível)**
*   **Responsabilidade:** Interface direta com o Kernel Linux via POSIX.
*   **Tecnologia:** Usa Raw Sockets (`AF_PACKET`, `SOCK_RAW`) para bypassar a stack TCP/IP do SO.
*   **Recepção Assíncrona:** Implementada com `epoll` em modo Edge-Triggered (`EPOLLET`), substituindo a abordagem frágil baseada em sinais (`SIGIO`). O processo dorme sem gastar CPU até um frame chegar na placa de rede virtual.

**NIC (Network Interface Controller)**
*   **Responsabilidade:** Gerenciamento de memória e despacho de eventos.
*   **Pool de Buffers:** Alocação estática (`FrameBuffer_Pool`). Evita *memory leaks* e o overhead de alocar memória dinâmica no caminho crítico de rede.
*   **Task Dedicada:** Mantém uma Thread/Task (`Receive_Data_Task`) bloqueada no `epoll`. Quando acorda, injeta os dados no buffer e dispara as notificações.

---

## Slide 3: Roteamento e Padrão de Projeto (`relib.protocol` e `obslib`)

**Observer/Observed (`obslib`)**
*   **Responsabilidade:** Desacoplar a recepção de pacotes das camadas superiores.
*   **Vantagem:** A NIC não precisa saber quem está esperando o pacote. Ela apenas "grita" que um pacote de determinado protocolo chegou.
*   **Concorrência:** Usa `Concurrent_Observer` (Fila protegida + Semáforo) para passar dados com segurança da Task de recepção da NIC para a Thread principal da aplicação.

**Protocol (`relib.protocol`)**
*   **Responsabilidade:** Multiplexação de conexões.
*   **Funcionamento:** Semelhante a portas UDP/TCP. Permite que múltiplos componentes de software rodem sobre a mesma placa de rede física (MAC único), separando o tráfego por "Portas Lógicas".

---

## Slide 4: A Interface do Usuário (`relib.communicator`)

**Communicator**
*   **Responsabilidade:** Ponto de contato final com a aplicação cliente (ECU, Sensores, etc).
*   **Simplicidade:** Oferece métodos bloqueantes clássicos (`Send` e `Receive`). 
*   **Rastreabilidade:** O método `Receive` devolve não apenas a mensagem (`relib.message`), mas também o endereço de quem enviou (`From: Address`), garantindo a capacidade de responder diretamente à origem (necessário para as próximas etapas do projeto).
