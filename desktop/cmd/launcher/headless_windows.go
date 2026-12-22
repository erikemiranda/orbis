//go:build windows

package main

import (
	"context"
	"fmt"
	"orbis-desktop/internal/host"
	"orbis-desktop/internal/winlocal"
	"os"
	"os/signal"
	"path/filepath"
	"time"
)

// Set via linker for the native companion; ordinary legacy web launchers can
// still opt into headless mode explicitly. A companion double-click never
// falls through to the browser path.
var headlessOnly = "false"

func headlessError(code int, msg string) int {
	fmt.Fprintln(os.Stderr, msg)
	return code
}

func runHeadless(probe bool) int {
	d, e := winlocal.AppData()
	if e != nil {
		return headlessError(host.HeadlessError, e.Error())
	}
	state := host.ClassifyHeadless(host.RunningInstance(d, host.LocalPort))
	if state == host.HeadlessOK {
		return state
	}
	if state == host.HeadlessConflict {
		return headlessError(state, "Outra versão do servidor Orbis (ou o servidor de navegador) está ativa. Salve e encerre-a antes de abrir o Orbis nativo.")
	}
	if probe {
		return state
	}
	release, e := winlocal.SingleInstance("Host")
	if e != nil {
		// Another process may be preparing the payload and PHP. Wait briefly for
		// verified readiness, but never stop or replace that process.
		deadline := time.Now().Add(12 * time.Second)
		for time.Now().Before(deadline) {
			state = host.ClassifyHeadless(host.RunningInstance(d, host.LocalPort))
			if state == host.HeadlessOK {
				return state
			}
			if state == host.HeadlessConflict {
				return headlessError(state, "Servidor de outra versão ou modo já ativo.")
			}
			time.Sleep(250 * time.Millisecond)
		}
		return headlessError(host.HeadlessBusy, "O servidor ainda está iniciando. Aguarde e tente novamente.")
	}
	defer release()
	// Re-check after obtaining the existing shared mutex; an older host may
	// have finished bootstrap between the first probe and the mutex call.
	state = host.ClassifyHeadless(host.RunningInstance(d, host.LocalPort))
	if state == host.HeadlessOK {
		return state
	}
	if state == host.HeadlessConflict {
		return headlessError(state, "Servidor de outra versão ou modo já ativo.")
	}
	runtimeDir, e := host.ExtractPayload(d, payload)
	if e != nil {
		return headlessError(host.HeadlessError, "Falha ao preparar o ambiente local: "+e.Error())
	}
	phpDir := filepath.Join(runtimeDir, "php")
	phpArgs := []string{"-n", "-d", "display_errors=0", "-d", "log_errors=0", "-d", "memory_limit=256M", "-d", "post_max_size=6M", "-d", "upload_max_filesize=5M", "-d", "max_execution_time=0"}
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt)
	defer cancel()
	instance, e := host.StartHeadless(ctx, d, runtimeDir, filepath.Join(phpDir, "php.exe"), phpArgs, host.PrivateAddresses(), host.LocalPort, host.LANPort)
	if e != nil {
		return headlessError(host.HeadlessError, "Não foi possível iniciar o ambiente local: "+e.Error())
	}
	// The user can close and reopen the WPF interface independently. The
	// companion remains alive until authenticated local stop, logoff, or failure.
	if e = instance.Wait(ctx); e != nil && ctx.Err() == nil {
		return headlessError(host.HeadlessError, "Servidor local encerrou inesperadamente: "+e.Error())
	}
	return host.HeadlessOK
}
