# Mini-Git: interface de paineis (TUI) sobre o core.
#
# Cada camada compila SO com os cabecalhos que ela pode usar: se o core
# incluir algo da TUI (ex.: "paineis.h"), a compilacao falha.
#
#   estruturas  ->  so ela mesma
#   core        ->  estruturas
#   tui         ->  core + estruturas + curses
#
# Plataforma: o Makefile descobre sozinho se esta no Linux/macOS ou no
# Windows e gera UM executavel so:
#
#   Linux/macOS             make                      -> ./minigit      (ncurses)
#   Windows (MSYS2/MinGW)   make                      -> minigit.exe    (PDCurses)
#   Linux gerando p/ Win    make PLATAFORMA=windows   -> minigit.exe    (cross, mingw-w64)
#
# Para o cross-compile, aponte PDCURSES_DIR para o PDCurses ja compilado
# (veja o README): make PLATAFORMA=windows PDCURSES_DIR=~/PDCurses-3.9

ifeq ($(OS),Windows_NT)
  NATIVO = windows
else
  NATIVO = unix
endif
PLATAFORMA ?= $(NATIVO)

CFLAGS  = -Wall -Wextra -std=c99 -MMD -MP

ifeq ($(PLATAFORMA),windows)
  EXE = minigit.exe
  # gerando .exe a partir do Linux: usa o compilador cruzado do mingw-w64
  ifneq ($(NATIVO),windows)
    ifeq ($(origin CC),default)
      CC = x86_64-w64-mingw32-gcc
    endif
  endif
  ifdef PDCURSES_DIR
    CURSES_CFLAGS ?= -I$(PDCURSES_DIR)
    CURSES_LIBS   ?= $(PDCURSES_DIR)/wincon/pdcurses.a
  else ifeq ($(NATIVO),windows)
    # PDCurses do MSYS2 (pacote mingw-w64-x86_64-pdcurses): o curses.h fica
    # em include/pdcurses/ e a lib padrao (libpdcurses.a) abre uma janela
    # grafica propria; a _wincon roda dentro do terminal (PowerShell/cmd).
    # cygpath converte /mingw64 para C:/msys64/mingw64, que o gcc entende.
    MINGW_DIR     := $(shell cygpath -m /mingw64 2>/dev/null)
    CURSES_CFLAGS ?= -I$(MINGW_DIR)/include/pdcurses -DPDC_WIDE -DPDC_FORCE_UTF8
    CURSES_LIBS   ?= -lpdcurses_wincon
  else
    CURSES_CFLAGS ?=
    CURSES_LIBS   ?= -lpdcurses
  endif
  # o PDCurses 4.x usa PlaySoundW (beep), que fica na winmm; no link estatico
  # ela precisa ser passada explicitamente, depois da lib do curses
  CURSES_LIBS += -lwinmm
  # .exe estatico: roda em qualquer Windows sem precisar de DLL
  LDFLAGS += -static
else
  EXE = minigit
  CURSES_CFLAGS ?= $(shell pkg-config --cflags ncursesw 2>/dev/null)
  CURSES_LIBS   ?= $(shell pkg-config --libs ncursesw 2>/dev/null || echo -lncursesw)
endif

INC_ESTRUTURAS = -Iinclude/estruturas
INC_CORE       = $(INC_ESTRUTURAS) -Iinclude/core
INC_TUI        = $(INC_CORE) -Iinclude/tui

# objetos separados por plataforma: trocar de alvo nao mistura .o
BUILD = build/$(PLATAFORMA)
camada = $(patsubst src/%.c,$(BUILD)/%.o,$(wildcard src/$(1)/*.c))
OBJ_ESTRUTURAS = $(call camada,estruturas)
OBJ_CORE       = $(call camada,core)
OBJ_TUI        = $(call camada,tui)

all: $(EXE)

$(EXE): $(OBJ_ESTRUTURAS) $(OBJ_CORE) $(OBJ_TUI)
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $^ $(CURSES_LIBS)

$(BUILD)/estruturas/%.o: src/estruturas/%.c
	@mkdir -p $(@D)
	$(CC) $(CFLAGS) $(INC_ESTRUTURAS) -c $< -o $@

$(BUILD)/core/%.o: src/core/%.c
	@mkdir -p $(@D)
	$(CC) $(CFLAGS) $(INC_CORE) -c $< -o $@

$(BUILD)/tui/%.o: src/tui/%.c
	@mkdir -p $(@D)
	$(CC) $(CFLAGS) $(INC_TUI) $(CURSES_CFLAGS) -c $< -o $@

windows:
	$(MAKE) PLATAFORMA=windows

run: $(EXE)
	./$(EXE)

clean:
	rm -rf build minigit minigit.exe

-include $(wildcard $(BUILD)/*/*.d)

.PHONY: all windows run clean
