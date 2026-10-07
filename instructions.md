## Comunicação em Sistemas Autônomos Críticos

– Proposta de Projeto para INE5424 - Sistemas Operacionais II em 2026/2 –

Este documento apresenta a proposta de padrão de projeto para a disciplina de Sistemas

Operacionais II no segundo semestre de 2026. A proposta gira em torno do desenvolvimento de uma biblioteca de comunicação confiável e segura para sistemas autônomos críticos, ambientada no cenário de veículos autônomos.

Dentre os requisitos globais do projeto, temos:

- O desenvolvimento deve ser feito na linguagem de programação C++ utilizando apenas a C Standard Library (libc) e a C++ Standard Library em plataforma POSIX nativa1.

- Cada sistema autônomo (e.g. veículo) deve ser modelado como um macro-objeto que tem associado a si uma máquina virtual (VM) QEMU.

- Cada componente de cada um dos sistemas autônomos (e.g. sensor, fusor, modelo de ML) deve ser modelado como um macro-objeto que tem associado a si um processo do sistema operacional virtualizado.

- A comunicação via rede se dará sempre por broadcast no nível físico, com alcance limitado pelo domínio de colisão inerente da respectiva tecnologia (uma célula de rádio 5G ou uma rede local Ethernet). Portanto, domínios de colisão serão modelados simplesmente pela conexão de VMs em redes virtuais (VLANs) distintas ou, alternativamente, através da filtragem, na camada mais baixa da pilha de protocolos, de mensagens não pertinentes ao domínio.

- A biblioteca de comunicação deve apresentar uma API unificada para todos os agentes, independente de serem sistemas autônomos ou componentes dos mesmos. As mensagens trocadas entre os agentes têm tamanho máximo conhecido e menor do que a MTU da rede, logo, nunca serão fragmentadas e remontadas.

- Os eventos assíncronos da pilha de protocolos de comunicação em desenvolvimento neste projeto devem ser tratados pelo prisma do padrão de projeto Observer X Observed, com as entidades observadas notificando seus observadores para que atualizem seus estados. Em particular, a recepção de mensagens deve ser sempre assíncrona, sem protocolos de rendezvous, e os eventos de recepção de pacotes pelo kernel do SO devem ser imediatamente propagados às camadas superiores da pilha de protocolos. Essa propagação pode se dar tanto através da implementação de módulos específicos do protocolo para o kernel quando através de sinais POSIX.

- Os grupos serão constituídos por até 3 alunos e podem incluir alunos de ambas as turmas desde que os mesmos estejam presentes em todas as apresentações de andamento do projeto, em todos os atendimentos extraclasse e também na apresentação final.

- Depois de desenvolver e testar cada etapa do projeto, os grupos submeterão, via Moodle, um link para um commit específico em seu próprio repositório Git, com todas as especificações e diagramas de projeto localizados em uma pasta chamada “doc”. Este commit deve, preferencialmente, ser resultado do merge de um branch da etapa com o branch main. Independentemente do merge, os artefatos a serem avaliados devem, obrigatoriamente, estar sempre no branch main. Na raiz da árvore de desenvolvimento, deve existir um Makefile capaz de acionar a compilação e a execução de todos os testes pertinentes a avaliação simplesmente com o comando make. Os slides usados nas apresentações de andamento de cada uma das etapas do projeto devem estar na mesma pasta “doc” no Git. As apresentações devem conter uma avaliação simples de desempenho com latência média observada durante os testes, a qual deve ser computada automaticamente ao final da sequência executada pelo make.


## API

conjunto de primitivas básicas, respeitando a mesma API, cuja especificação inicial segue abaixo destacada em azul:

Tanto os sistemas autônomos quanto seus componentes se comunicarão através do mesmo

```
// Fundamentals for Observer X Observed
template <typename T, typename Condition = void>
class Conditional_Data_Observer;
template <typename T, typename Condition = void>
class Conditionally_Data_Observed;
// Conditional Observer x Conditionally Observed with Data decoupled by a Semaphore
template<typename D, typename C = void>
class Concurrent_Observer;
template<typename D, typename C = void>
class Concurrent_Observed
{
friend class Concurrent_Observer<D, C>;
public:
typedef D Observed_Data;
typedef C Observing_Condition;
typedef Ordered_List<Concurrent_Observer<D, C>, C> Observers;
public:
Concurrent_Observed() {}
~Concurrent_Observed() {}
void attach(Concurrent_Observer<D, C> * o, C c) {
_observers.insert(o);
}
void detach(Concurrent_Observer<D, C> * o, C c) {
_observers.remove(o);
}
bool notify(C c, D * d) {
bool notified = false;
for(Observers::Iterator obs = _observers.begin(); obs != _observers.end(); obs++) {
if(obs->rank() == c) {
obs->update(c, d);
notified = true;
}
}
return notified;
}
private:
Observers _observers;
};
template<typename D, typename C>
class Concurrent_Observer
{
friend class Concurrent_Observed<D, C>;
public:
typedef D Observed_Data;
typedef C Observing_Condition;
public:
Concurrent_Observer(): _semaphore(0) {}
~Concurrent_Observer() {}



void update(C c, D * d) {

_data.insert(d); _semaphore.v();

}

D * updated() {

_semaphore.p();

}

private:

return _data.remove();

Semaphore _semaphore; List<D> _data;

};


// Network
class Ethernet; // all necessary definitions and formats
template <typename Engine>
class NIC: public Ethernet, public Conditional_Data_Observed<Buffer<Ethernet::Frame>,
Ethernet::Protocol>, private Engine
{
public:
static const unsigned int BUFFER_SIZE =
Traits<NIC>::SEND_BUFFERS +
Traits<NIC>::RECEIVE_BUFFERS;
typedef Ethernet::Address Address;
typedef Ethernet::Protocol Protocol_Number;
typedef Conditional_Data_Observer<Buffer<Ethernet::Frame>, Ethernet::Protocol> Observer;
typedef Conditionally_Data_Observed<Buffer<Ethernet::Frame>, Ethernet::Protocol> Observed;
protected:
NIC();
public:
~NIC();
int send(Address dst, Protocol_Number prot, const void * data, unsigned int size);
int receive(Address * src, Protocol_Number * prot, void * data, unsigned int size);
Buffer<Ethernet::Frame> * alloc(Address dst, Protocol_Number prot, unsigned int size);
int send(Buffer<Ethernet::Frame> * buf);
void free(Buffer<Ethernet::Frame> * buf);
int unmarshal(Buffer<Ethernet::Frame> * buf, Address * src, Address * dst, void * data,
unsigned int size);
const Address & address();
void address(Address address);
const Statistics & statistics();
void attach(Observer * obs, Protocol_Number prot); // possibly inherited
void detach(Observer * obs, Protocol_Number prot); // possibly inherited
private:
Statistics _statistics;
Buffer<Ethernet::Frame> _buffer[BUFFER_SIZE];
};

// Communication Protocol
template <typename NIC>
class Protocol: private typename NIC::Observer
{
public:
static const typename NIC::Protocol_Number PROTO =
Traits<Protocol>::ETHERNET_PROTOCOL_NUMBER;
typedef typename NIC::Buffer Buffer;
typedef typename NIC::Address Physical_Address;
typedef XXX Port;
typedef Conditional_Data_Observer<Buffer<Ethernet::Frame>, Port> Observer;
typedef Conditionally_Data_Observed<Buffer<Ethernet::Frame>, Port> Observed;
class Address
{
public:
enum Null;
public:
Address();
Address(const Null & null);
Address(Physical_Address paddr, Port port);
operator bool() const { return (_paddr || _port); }
bool operator==(Address a) { return (_paddr == a._paddr) && (_port == a._port); }
private:
Physical_Address _paddr;
Port _port;
};
class Header;
static const unsigned int MTU = NIC::MTU - sizeof(Header);
typedef unsigned char Data[MTU];
class Packet: public Header
{
public:
Packet();
Header * header();
template<typename T>
T * data() { return reinterpret_cast<T *>(&_data); }
private:
Data _data;
} __attribute__((packed));
protected:
Protocol(NIC * nic): _nic(nic) { _nic->attach(this, PROTO); }
public:
~Protocol() { _nic->detach(this, PROTO); }
static int send(Address from, Address to, const void * data, unsigned int size);
// Buffer * buf = NIC::alloc(to.paddr, PROTO, sizeof(Header) + size)
// NIC::send(buf)
static int receive(Buffer * buf, Address from, void * data, unsigned int size);
// unsigned int s = NIC::receive(buf, &from.paddr, &to.paddr, data, size)
// NIC::free(buf)
// return s;
static void attach(Observer * obs, Address address);
static void detach(Observer * obs, Address address);

private:

void update(typename NIC::Observed * obs, NIC::Protocol_Number prot, Buffer * buf) {

if(!_observed.notify(buf)) // to call receive(...);

_nic->free(buf);

}

private:

NIC * _nic;

// Channel protocols are usually singletons static Observed _observed;

};


// Communication End-Point (for client classes)

class Message;

template <typename Channel> class Communicator: public Concurrent_Observer<typename Channel::Observer::Observed_Data,

typename Channel::Observer::Observing_Condition>

{

typedef Concurrent_Observer<typename Channel::Observer::Observed_Data,

typename Channel::Observer::Observing_Condition> Observer;

public:

typedef typename Channel::Buffer Buffer; typedef typename Channel::Address Address;

public:

Communicator(Channel * channel, Address address): _channel(channel), _address(address) {

_channel->attach(this, address);

} ~Communicator() { Channel::detach(this, _address); }

bool send(const Message * message) {

return (_channel->send(_address, Channel::Address::BROADCAST, message->data(),

message->size()) > 0);

}

bool receive(Message * message) {

Buffer * buf = Observer::updated(); // block until a notification is triggered Channel::Address from; int size = _channel->receive(buf, &from, message->data(), message->size()); // . . . if(size > 0)

return true;

}

private:

void update(typename Channel::Observed * obs, typename

Channel::Observer::Observing_Condition c, Buffer * buf) { Observer::update(c, buf); // releases the thread waiting for data

}

private:

Channel * _channel; Address _address;

};
```

## 1. Preparação do Cenário de Comunicação entre Sistemas Autônomos

Nesta etapa, uma versão minimalista da API deve ser implementada para suportar a modelagem

do cenário de comunicação entre sistemas autônomos que sustentará as demais etapas. A comunicação entre sistemas autônomos, ou seja, entre as VMs que abstraem veículos, deve ser feita com raw sockets para a transferência de frames Ethernet (sem IP) através da classe Engine referenciada na especificação da API. Os testes devem modelar ao menos 5 veículos implementados como VMs QEMU e cujos componentes (e.g. sensores, powertrain, ECUs) devem ser implementados como processos POSIX. As VMs devem se comunicar via uma rede virtual privada. [URL 🔗](https://www.opensourceforu.com/2015/03/a-guide-to-using-raw-sockets/)

## Mensagens

Nesta etapa, as mensagens são um simples array de bytes encapsulados em um frame Ethernet

como payload:

```M = {.*}```

## Identificadores

A plena identificação dos atores da comunicação é fundamental para o correto funcionamento da

biblioteca sendo desenvolvida e pode ser feita de muitas formas diferentes. Os endereços na classe NIC (i.e. NIC::Address) são endereços Ethernet (a.k.a. MAC Address), e podem ser utilizados para identificar as VMs, mas é importante lembrar que uma mesma máquina, com mais de uma placa de rede, terá mais de um desses endereços. Além disso, é importante ter-se em mente que os requisitos do projeto exigem que o endereço destino na camada de enlace seja o de broadcast (FF:FF:FF:FF:FF:FF).

## 2. Comunicação entre Componentes de um mesmo Sistema Autônomo

Nesta etapa, a API implementada na etapa anterior para a comunicação entre sistemas autônomos

deve ser estendida para suportar a comunicação entre os componentes de um mesmo sistema, ou seja, entre processos rodando em uma mesma VM. Toda a diferenciação deve ser confinada à classe Engine referenciada na especificação da API, sendo que esta segunda Engine deve ser implementada usando memória compartilhada em um modelo Produtor X Consumidor no contexto de IPCs System V (i.e. shm_open or mmap).

## Endereços Lógicos

Os endereços da classe Protocol (i.e. Protocol::Address) permitem a multiplexação das NICs para

suportar múltiplas sessões do protocolo e devem ser únicos neste sentido. Utilizar-se diretamente NIC::Address como Protocol::Physical_Address e os PIDs dos processos como Protocol::Port é tentador, pois a combinação gera números globalmente únicos e tem um regra de formação clara e de baixíssimo custo computacional. Entretanto, como uma VM poderia saber o PID de um processo rodando em outra VM para a comunicação entre sistemas?

A classe Communicator não usa endereçamento explícito, relegando qualquer forma de

identificação de origem e destino das mensagens às próprias mensagens ou às outras entidades na pilha de comunicação. Todavia, como será visto na etapa 3, o recebedor de uma mensagem deve conseguir identificar as entidades necessárias para respondê-la.

## Mensagens

Nesta etapa, as mensagens, além do array de bytes, agora denominado payload, devem incluir, ao

menos, informações sobre a origem da mesma, de forma que possa ser respondida:

```M = {origin, payload}```

## 3. Sincronização Temporal

As mensagens (classe Message na API) devem ser etiquetadas com um timestamp na origem. Os sistemas autônomos devem sincronizar seus relógios com uma precisão que permita a inequívoca identificação das mensagens através do endereço de origem em combinação com os timestamps (um mesmo agente não pode enviar duas mensagens ao mesmo tempo na percepção de toda a rede). 

Os componentes de um mesmo sistema autônomo compartilham a percepção do tempo e concordam com exatidão sobre o tempo transcorrido desde um etiquetamento local (i.e. todos os processos da mesma VM têm acesso ao tempo do etiquetador).

Já a sincronização dos relógios dos sistemas autônomos deve ser feita através de uma implementação simplificada do Precision Time Protocol (IEEE 1588). A escolha de qual dos agentes proverá a base para tal sincronização pode ser, neste momento, arbitrária. Pode inclusive ser feita por um agente específico para tal propósito (e.g. uma RSU no contexto de sistemas inteligentes de transporte ou uma base station no contexto de comunicação móvel celular).

Um módulo de kernel deve ser implementado nesta etapa para encapsular o relógio lógico que será ajustado pelo PTP. 

## Mensagens

Nesta etapa, as mensagens seguem o seguinte formato:

```
M = {origin, timestamp, payload}

PTP = {address / origin, timestamp, ptp frame}
```