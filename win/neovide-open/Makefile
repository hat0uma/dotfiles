CC      := gcc
CFLAGS  := -mwindows -municode -O2 -Wall -Wextra
LDFLAGS := -lshell32 -luser32 -lkernel32
TARGET  := neovide-open.exe
SRC     := main.c

.PHONY: all build install uninstall clean

all: build

build: $(TARGET)

$(TARGET): $(SRC)
	$(CC) $(CFLAGS) -o $@ $< $(LDFLAGS)

install: $(TARGET)
	pwsh -NoProfile -ExecutionPolicy Bypass -File ../setup_neovide_open.ps1 -BuiltExe $(TARGET)

uninstall:
	pwsh -NoProfile -ExecutionPolicy Bypass -File ../setup_neovide_open.ps1 -Uninstall

clean:
	pwsh -NoProfile -Command "if (Test-Path '$(TARGET)') { Remove-Item -Force '$(TARGET)' }"
