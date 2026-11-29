# Mini-Git – Lista, Pilha e Fila integradas

**Grupo:** MINI GIT – Projeto de Algoritmos, Universidade Católica de Santos

Este repositório junta as três entregas anteriores num único programa:

| Entrega | Estrutura | Parte do mini-git | Repositório de origem |
|---|---|---|---|
| 2 | Lista sequencial | Histórico de commits (`log`) | `MiniGitEntrega2` |
| 3 | Pilha | Stash (`stash`, `stash pop`) | `MiniGitPilha` |
| 4 | Fila circular | Staging (`add`) | `MiniGitFila` |

Juntas, elas formam o fluxo de um Git de verdade: o arquivo entra no **staging** (fila), o
**commit** esvazia o staging e grava no **histórico** (lista), e o **stash** guarda o
staging pela metade numa **pilha** para recuperar depois.

![Fluxo do mini-git: add coloca o arquivo no staging (fila); commit move o staging para o histórico (lista); stash move o staging para a pilha; stash pop devolve ao staging](docs/fluxo.svg)

A interface é uma TUI de painéis no estilo do [lazygit](https://github.com/jesseduffield/lazygit),
feita com ncurses (Linux/macOS) ou PDCurses (Windows).

## Como compilar e rodar

O `Makefile` descobre sozinho se está no Linux/Unix ou no Windows e gera **um executável só**:

| Onde você está | Comando | Gera | Biblioteca |
|---|---|---|---|
| Linux / macOS | `make` | `./minigit` | ncurses |
| Windows (MSYS2 / MinGW) | `make` | `minigit.exe` | PDCurses |
| Linux, gerando para Windows | `make windows PDCURSES_DIR=...` | `minigit.exe` | PDCurses (cross-compile) |

Também existem `make run` e `make clean`. Os objetos ficam em `build/unix/` ou
`build/windows/`, então trocar de plataforma não mistura nada.

### Linux / macOS

```
sudo pacman -S ncurses            # Arch
sudo apt install libncurses-dev   # Debian/Ubuntu
make
./minigit
```

### Windows: recomendado usar o WSL

No Windows, **recomendamos testar o projeto pelo [WSL](https://learn.microsoft.com/pt-br/windows/wsl/install)**
(Ubuntu), seguindo os passos de Linux acima:

```
sudo apt install build-essential libncurses-dev
make
./minigit
```

Assim o programa roda igual ao ambiente em que foi desenvolvido e testado, sem as
restrições que o Windows coloca sobre executáveis.

> **Por que não rodar o `minigit.exe` direto?** No Windows 11, o **Controle Inteligente
> de Aplicativos** (Segurança do Windows → Controle de aplicativos e do navegador) vem
> ligado em muitas máquinas. Ele bloqueia qualquer `.exe` sem assinatura digital e sem
> reputação na Microsoft, que é o caso de qualquer programa recém-compilado. A
> compilação funciona, mas ao abrir o executável aparece *"Uma política de Controle de
> Aplicativo bloqueou este arquivo"*. `Unblock-File` não resolve. A única saída é
> desligar o recurso, e em muitas versões do Windows ele não pode ser religado sem
> reinstalar o sistema. Por isso o WSL é o caminho recomendado.

### Windows nativo (`minigit.exe`)

Para quem não tem esse bloqueio, ou quer gerar o `.exe` mesmo assim: pelo PowerShell,
na pasta do repositório,

```powershell
powershell -ExecutionPolicy Bypass -File .\setup.ps1
```

O script verifica o que já está instalado e **pergunta antes de baixar** cada coisa que
falta: o [MSYS2](https://www.msys2.org/) (via `winget`) e os pacotes `make`,
`mingw-w64-x86_64-gcc` e `mingw-w64-x86_64-pdcurses` (via `pacman`). Depois ele oferece
compilar e rodar o `minigit.exe`, que roda direto no PowerShell/cmd.

Ou, manualmente, no terminal **MSYS2 MINGW64**:

```
pacman -S make mingw-w64-x86_64-gcc mingw-w64-x86_64-pdcurses
make
./minigit.exe
```

O `.exe` é ligado estaticamente (`-static`), então não precisa de DLL; só esbarra no
bloqueio descrito acima. Se o PDCurses estiver em outro lugar, passe as flags na mão:
`make CURSES_CFLAGS=-I<dir> CURSES_LIBS=<dir>/wincon/pdcurses.a`.

### Gerando o `.exe` a partir do Linux

Precisa do compilador cruzado (`sudo pacman -S mingw-w64-gcc` no Arch,
`sudo apt install gcc-mingw-w64-x86-64` no Debian/Ubuntu) e do PDCurses compilado para
Windows:

```
curl -L https://github.com/wmcbrine/PDCurses/archive/refs/tags/3.9.tar.gz | tar xz
make -C PDCurses-3.9/wincon CC=x86_64-w64-mingw32-gcc AR=x86_64-w64-mingw32-ar \
     STRIP=x86_64-w64-mingw32-strip WIDE=Y UTF8=Y pdcurses.a
make windows PDCURSES_DIR=$PWD/PDCurses-3.9
```

### Sem o `make`

```
gcc -std=c99 -Iinclude/estruturas -Iinclude/core -Iinclude/tui \
    src/estruturas/*.c src/core/*.c src/tui/*.c -lncursesw -o minigit
```

Compila sem avisos com `-Wall -Wextra -Wpedantic` e roda sem erros com
`-fsanitize=address,undefined`.

## Arquitetura: interface separada das funcionalidades

![Camadas: a TUI chama o core; o core usa fila, pilha e lista; a TUI só lê as estruturas para listar](docs/camadas.svg)

```
include/ e src/
  estruturas/   fila, pilha, lista, tipos       ← não sabem o que é git, não imprimem
  core/         minigit, repositorio            ← regras do mini-git, sem printf e sem teclado
  tui/          tui, estado, paineis, teclas,   ← interface de painéis (ncurses)
                acoes, popup, main
```

| Camada | Pode usar | Não pode usar |
|---|---|---|
| `estruturas` | só ela mesma | I/O, core, interfaces |
| `core` | `estruturas` | `printf`, teclado, curses, TUI |
| `tui` | `core`, `estruturas` (só leitura), curses | — |

O `Makefile` faz a ferramenta conferir essas regras:

- cada camada compila só com os `-I` permitidos. Se o core tentar
  `#include "paineis.h"`, a compilação falha;
- as flags do curses (`CURSES_CFLAGS`) só entram na compilação da TUI.

### O core: dados prontos e resultado em código

Toda operação que altera o repositório está em `include/core/minigit.h`. Ela recebe os dados
já lidos e devolve um `mg_status`:

```c
mg_status mg_add(Repositorio *r, const char *nome);
mg_status mg_commit(Repositorio *r, const char *mensagem, const char *autor, Commit *criado);
mg_status mg_stash(Repositorio *r, const char *descricao, Stash *criado);
mg_status mg_stash_pop(Repositorio *r, Stash *recuperado, int *devolvidos);
...
const char *mg_mensagem(mg_status s);     /* "staging cheio (maximo de 5 arquivos)" */
```

A TUI decide **como pedir** os dados (popup) e **como mostrar** o resultado (linha de
aviso colorida). Uma interface nova reaproveitaria o core sem mudar nada nele. As funções
`mg_pode_add`, `mg_pode_commit` e `mg_pode_stash` permitem perguntar antes de pedir dados
(não faz sentido pedir a mensagem do commit com o staging vazio).

Para **listar**, a TUI lê as estruturas por funções que não alteram nada:
`queue_get(f, i)`, `stack_get(p, i)` e `lst_get(l, k)`. A TUI não acessa `dados[]`,
`itens[]`, `comeco` ou `topo` diretamente.

Mais detalhes, incluindo como criar um comando novo, em
[`docs/arquitetura.md`](docs/arquitetura.md).

## Interface de painéis (TUI)

```
┌[1] Status──────────────────┐┌Detalhes──────────────────────────────────────────────────┐
│mini-git  commits 1/10      ││commit 1                                                  │
│staging 0/5  stash 1/5      ││Autor:     Nicolas                                        │
└────────────────────────────┘│Mensagem:  tela de login                                  │
┌[2] Staging (fila)──────────┐│                                                          │
│(vazio)                     ││Arquivos (na ordem em que sairam do staging):             │
│                            ││  1. diff.c (add 3)                                       │
└────────────────────────────┘│  2. main.c (add 4)                                       │
┌[3] Commits (lista)─────────┐│                                                          │
│  1 tela de login           ││Lista: 'd' remove o commit selecionado, de qualquer       │
│                            ││posicao.                                                  │
└────────────────────────────┘│                                                          │
┌[4] Stash (pilha)───────────┐│                                                          │
│stash@{0} login pela metade ││                                                          │
│                            ││                                                          │
└────────────────────────────┘└──────────────────────────────────────────────────────────┘
 Commit 1 criado com 2 arquivo(s). Staging vazio.
 d: remover commit   c: commit   Tab: proximo painel   j/k: mover   ?: ajuda   q: sair
```

À esquerda ficam as três estruturas, uma em cada painel. À direita aparece o detalhe do
item selecionado. Embaixo ficam o resultado da última ação e as teclas do painel ativo.

| Tecla | Painel | O que faz | Core |
|---|---|---|---|
| `1`–`4`, `Tab`, `h`/`l` | qualquer | troca de painel | — |
| `j`/`k`, setas | qualquer | move o cursor | — |
| `a` | qualquer | add (popup com o nome) | `mg_add` |
| `c` | qualquer | commit (popups de mensagem e autor) | `mg_commit` |
| `u` | Staging | tira o arquivo da frente | `mg_unstage_primeiro` |
| `s` | Staging | guarda o staging no stash | `mg_stash` |
| `d` | Commits | remove o commit selecionado (pede confirmação) | `mg_remover_commit` |
| `g` | Stash | stash pop: devolve o topo ao staging | `mg_stash_pop` |
| `d` | Stash | stash drop: descarta o topo (pede confirmação) | `mg_stash_drop` |
| `?` | qualquer | ajuda com as teclas do painel | — |
| `q` | qualquer | sair | — |

A TUI mostra as regras de cada estrutura:

- No **Stash**, o cursor pode ir até `stash@{2}`, mas `g` e `d` sempre agem em
  `stash@{0}`, porque numa pilha só o topo sai.
- No **Staging**, `u` tira sempre o arquivo da frente, porque numa fila só a frente sai.
- Nos **Commits**, `d` remove o commit selecionado em qualquer posição, porque uma lista
  remove de qualquer lugar.

Esc cancela qualquer popup. O terminal precisa ter pelo menos 72×18.

`lst_concatenar` está implementada, mas não aparece na interface: ela será usada para
juntar históricos (merge) na Entrega Final.

## Limites

| Estrutura | Constante | Máximo |
|---|---|---|
| Staging (fila) | `MAX_QUEUE` = `MAX_STAGING` | 5 arquivos |
| Stash (pilha) | `STACK_MAX` | 5 stashes |
| Histórico (lista) | `LST_MAX` | 10 commits |

Cada commit e cada stash guardam até `MAX_STAGING` arquivos, porque recebem o staging
inteiro.

## Casos especiais

| Caso | O que acontece |
|---|---|
| Staging vazio | Commit, stash ou tirar o primeiro mostram um aviso |
| Staging cheio | O 6º arquivo é recusado: "staging cheio (maximo de 5 arquivos)" |
| Arquivo repetido | Recusado no `add`; no `stash pop`, o arquivo que já está no staging não é duplicado |
| `stash pop` sem espaço | O stash **continua na pilha** e o staging não muda: primeiro o `top` confere se cabe, só depois o `pop` tira |
| Histórico cheio | O 11º commit é recusado, e o staging fica intacto |
| Stash cheio | O 6º stash é recusado, e o staging fica intacto |
| Valor inválido | Nome vazio, com espaço ou longo demais, mensagem, autor ou descrição vazios, id que não existe: aviso, e nada muda |
| Esc num popup, tecla sem ação, terminal pequeno | Cancela sem mudar nada / avisa na linha de baixo / pede um terminal maior |

## Exemplo de uso

| Tecla | Popup | Resultado na linha de aviso |
|---|---|---|
| `a` | `login.c` | login.c entrou no fim do staging (enqueue). |
| `a` | `login.h` | login.h entrou no fim do staging (enqueue). |
| `2`, `s` | `login pela metade` | Stash 1 guardado no topo (push) com 2 arquivo(s). |
| `a` | `diff.c` | diff.c entrou no fim do staging (enqueue). |
| `4`, `g` | — | Stash 1 recuperado (pop): 2 arquivo(s) voltaram ao staging. |
| `c` | `tela de login`, `Nicolas` | Commit 1 criado com 3 arquivo(s). Staging vazio. |

Os arquivos que voltaram do stash entram no **fim** da fila, atrás do `diff.c`, e o
commit os tira na ordem da fila (`diff.c`, `login.c`, `login.h`): FIFO no staging, LIFO
no stash e ordem cronológica no histórico.

## O que mudou em relação às entregas separadas

1. Código em camadas, `include/<camada>/` e `src/<camada>/`; o `Makefile` compila cada
   camada só com os cabeçalhos permitidos, em `build/`, e recompila só o que mudou.
2. As regras saíram dos comandos e foram para o **core** (`mg_*`), sem `printf` e sem
   teclado. A interface só pede dados e mostra o resultado.
3. Os tipos do domínio (`Arquivo`, `Stash`, `Commit`) foram para `tipos.h`. O `Stash`
   deixou de guardar os arquivos como texto (`char arquivos[60]`) e passou a guardar o
   vetor de `Arquivo` do staging, para o `stash pop` devolvê-los à fila. O `Commit`
   ganhou o mesmo vetor.
4. A lista passou a usar `lst_info`, como a fila e a pilha, e ganhou `lst_init`,
   `lst_isfull` e `lst_get`. A fila ganhou `queue_len` e `queue_get`; a pilha,
   `stack_len` e `stack_get`, e as funções de leitura da pilha passaram a receber
   `const pilha *`.
5. `lst_remover` também recusa `val` nulo, como `pop` e `dequeue` já faziam.
6. Comandos que só existem com as estruturas juntas: commit a partir do staging, `stash`
   do staging, `stash pop` de volta ao staging e `stash drop`.
7. Nova interface de painéis, inspirada no lazygit. O antigo menu numerado (CLI) foi
   removido: a TUI é a única interface.
8. Um executável só (`minigit` ou `minigit.exe`), com a plataforma detectada pelo
   `Makefile`.
