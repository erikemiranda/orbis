//go:build windows

package main

import (
	"bufio"
	"context"
	"errors"
	"fmt"
	"os"
	"os/signal"
	"strings"
	"time"

	"orbis-desktop/internal/bridge"
	"orbis-desktop/internal/winlocal"
)

func enterCode() (string, error) {
	fmt.Println("Emparelhe a IA local em Orbis (Configurações > IA > Nova conexão local).")
	fmt.Print("Cole o código de conexão da ponte e pressione Enter (entrada oculta): ")
	show, e := winlocal.HideInput()
	if e != nil {
		fmt.Println()
		return "", e
	}
	s, e := bufio.NewReader(os.Stdin).ReadString('\n')
	show()
	fmt.Println()
	if e != nil {
		return "", errors.New("entrada cancelada")
	}
	s = strings.TrimSpace(s)
	if !bridge.ValidToken(s) {
		return "", errors.New("código de conexão inválido")
	}
	return s, nil
}
func pause() {
	fmt.Print("\nPressione Enter para fechar.")
	_, _ = bufio.NewReader(os.Stdin).ReadString('\n')
}
func finish(msg string) { fmt.Println(msg); pause() }
func main() {
	fmt.Println("ORBIS / PONTE DE IA LOCAL\nSomente no computador de casa. A plataforma funciona normalmente sem esta ponte.\n")
	flag := ""
	if len(os.Args) > 1 {
		flag = os.Args[1]
	}
	switch flag {
	case "--forget":
		if e := winlocal.ForgetToken(); e != nil {
			finish("Não foi possível remover a conexão.")
		} else {
			finish("Código local removido. Revogue também a conexão no Orbis para desautorizá-la.")
		}
		return
	case "--help", "-h":
		finish("Abra sem argumentos para conectar e trabalhar.\n--configure  Pareie com um novo código de conexão.\n--forget     Remova o código salvo deste computador.\nFeche a janela para interromper a IA local. Não altera o Orbis.")
		return
	case "", "--configure":
	default:
		finish("Opção inválida. Use --help.")
		return
	}
	release, e := winlocal.SingleInstance("AI-Bridge")
	if e != nil {
		finish("A ponte já está aberta ou não pôde iniciar.")
		return
	}
	defer release()
	token, e := winlocal.LoadToken()
	if flag == "--configure" || e != nil || !bridge.ValidToken(token) {
		token, e = enterCode()
		if e != nil {
			finish("Conexão não iniciada: " + e.Error())
			return
		}
		if e = winlocal.SaveToken(token); e != nil {
			finish("Não foi possível salvar o código de forma protegida; conexão não iniciada.")
			return
		}
	}
	c := bridge.NewClient(token)
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt)
	defer stop()
	fmt.Println("Código guardado de forma protegida (Windows DPAPI). Feche esta janela para desligar.")
	fmt.Println("Nenhum servidor é aberto na rede. A ponte usa apenas o Ollama local e o Orbis.")
	var status string
	say := func(s string) {
		if s != status {
			fmt.Println(s)
			status = s
		}
	}
	for ctx.Err() == nil {
		models, e := c.Models(ctx)
		if e != nil {
			say("Ollama desconectado. Abra o Ollama no PC e aguarde. A IA local fica indisponível, sem bloquear a plataforma.")
			if !wait(ctx, 6*time.Second) {
				break
			}
			continue
		}
		if len(models) == 0 {
			say("Ollama aberto, mas nenhum modelo local compatível foi encontrado. A ponte não instala modelos.")
			if !wait(ctx, 8*time.Second) {
				break
			}
			continue
		}
		say("Pronto. Modelos locais disponíveis: " + strings.Join(models, ", ") + ". Aguardando mensagens…")
		job, e := c.Claim(ctx)
		if errors.Is(e, bridge.ErrToken) {
			finish("Código inválido ou revogado. Execute com --configure para emparelhar novamente.")
			return
		}
		if e != nil {
			say("Conexão ao Orbis indisponível. Tentando novamente…")
			if !wait(ctx, 8*time.Second) {
				break
			}
			continue
		}
		if job == nil {
			if !wait(ctx, 3*time.Second) {
				break
			}
			continue
		}
		say("Processando uma mensagem na IA local…")
		result := c.Run(ctx, job)
		// Result posting retries transient network issues without re-running Ollama.
		for tries := 0; tries < 3 && ctx.Err() == nil; tries++ {
			e = c.Submit(ctx, result)
			if e == nil || !errors.Is(e, bridge.ErrOffline) {
				break
			}
			if !wait(ctx, 3*time.Second) {
				break
			}
		}
		if errors.Is(e, bridge.ErrToken) {
			finish("A conexão foi revogada. Emparelhe novamente com --configure.")
			return
		}
		if e != nil {
			say("Não foi possível devolver a resposta. Se necessário, reenvie a mensagem pelo Orbis.")
		}
		if e == nil {
			say("Resposta devolvida. Aguardando…")
		}
	}
}
func wait(ctx context.Context, d time.Duration) bool {
	t := time.NewTimer(d)
	defer t.Stop()
	select {
	case <-ctx.Done():
		return false
	case <-t.C:
		return true
	}
}
