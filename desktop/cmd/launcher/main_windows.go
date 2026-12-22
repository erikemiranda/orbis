//go:build windows

package main

import (
	"context"
	_ "embed"
	"fmt"
	"orbis-desktop/internal/backup"
	"orbis-desktop/internal/host"
	"orbis-desktop/internal/winlocal"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strings"
	"time"
)

//go:embed payload.zip
var payload []byte

func installed(bases []string, rel string) string {
	for _, base := range bases {
		if base == "" || !filepath.IsAbs(base) {
			continue
		}
		f := filepath.Join(base, rel)
		if i, e := os.Stat(f); e == nil && !i.IsDir() {
			return f
		}
	}
	return ""
}
func launch(d, app string) error {
	// Distinct top-level navigation prevents a browser app window from
	// remaining on the previous disconnected document after host restart.
	app += fmt.Sprintf("?orbis=%s&launch=%d", host.Version, time.Now().UnixMilli())
	bases := []string{os.Getenv("ProgramFiles(x86)"), os.Getenv("ProgramFiles"), os.Getenv("LOCALAPPDATA")}
	browsers := []struct{ name, path string }{{"Edge", `Microsoft\Edge\Application\msedge.exe`}, {"Chrome", `Google\Chrome\Application\chrome.exe`}}
	for _, b := range browsers {
		if f := installed(bases, b.path); f != "" {
			profile := filepath.Join(d, "Browser", b.name)
			if os.MkdirAll(profile, 0700) != nil {
				continue
			}
			cmd := exec.Command(f, "--app="+app, "--user-data-dir="+profile, "--no-first-run", "--no-default-browser-check")
			if cmd.Start() == nil {
				_ = cmd.Process.Release()
				return nil
			}
		}
	}
	return winlocal.OpenURL(app)
}
func main() {
	if len(os.Args) > 1 && (os.Args[1] == "--headless" || os.Args[1] == "--headless-probe") {
		if len(os.Args) != 2 {
			os.Exit(headlessError(host.HeadlessError, "Argumentos inválidos."))
		}
		os.Exit(runHeadless(os.Args[1] == "--headless-probe"))
	}
	if headlessOnly == "true" && len(os.Args) == 1 {
		os.Exit(runHeadless(false))
	}
	if headlessOnly == "true" && len(os.Args) > 1 && os.Args[1] != "--verify-backup" && os.Args[1] != "--extract-backup" && os.Args[1] != "--help" && os.Args[1] != "-h" {
		os.Exit(headlessError(host.HeadlessError, "Argumentos inválidos."))
	}
	if len(os.Args) > 1 && os.Args[1] == "--extract-backup" {
		if len(os.Args) != 4 {
			winlocal.Dialog("Orbis — Backup", "Uso: Orbis.exe --extract-backup \"C:\\caminho\\backup.zip\" \"C:\\pasta-vazia\"", true)
			return
		}
		d, e := winlocal.AppData()
		if e != nil {
			winlocal.Dialog("Orbis — Backup", "Perfil local indisponível.", true)
			return
		}
		if !filepath.IsAbs(os.Args[3]) {
			winlocal.Dialog("Orbis — Backup", "Escolha uma pasta absoluta vazia fora do perfil Orbis.", true)
			return
		}
		// Create profile root if absent solely to resolve it for the safety
		// boundary; no identity or database is created by extraction.
		if e = os.MkdirAll(d, 0700); e != nil || host.WithinProfile(os.Args[3], d) {
			winlocal.Dialog("Orbis — Backup", "Escolha uma pasta vazia existente fora do perfil Orbis.", true)
			return
		}
		if e = backup.ExtractVerified(os.Args[2], os.Args[3]); e != nil {
			winlocal.Dialog("Orbis — Backup", "Extração recusada. Nenhum dado ativo foi substituído.\n"+e.Error(), true)
			return
		}
		winlocal.Dialog("Orbis — Backup", "Cópia verificada e extraída na pasta escolhida. Nenhum dado ativo foi substituído. Siga as instruções de recuperação para usá-la.", false)
		return
	}
	if len(os.Args) > 1 && os.Args[1] == "--verify-backup" {
		if len(os.Args) != 3 {
			winlocal.Dialog("Orbis — Backup", "Uso: Orbis.exe --verify-backup \"C:\\caminho\\backup.zip\"", true)
			return
		}
		if e := backup.Verify(os.Args[2]); e != nil {
			winlocal.Dialog("Orbis — Backup", "A cópia não passou na verificação. Não a restaure.\n"+e.Error(), true)
			return
		}
		winlocal.Dialog("Orbis — Backup", "A estrutura do backup e todos os hashes do manifesto conferem. Nenhum dado ativo foi modificado.", false)
		return
	}
	if len(os.Args) > 1 && (os.Args[1] == "--help" || os.Args[1] == "-h") {
		winlocal.Dialog("Orbis", "Orbis "+host.Version+"\n\nSeu espaço de trabalho local. O PC armazena os dados e serve sincronização por HTTPS na rede privada. Abra Configurações para copiar o código de pareamento. Use a mesma rede Wi-Fi e mantenha Orbis em execução. Para desligar o servidor, use a opção nas Configurações.", false)
		return
	}
	d, e := winlocal.AppData()
	if e != nil {
		winlocal.Dialog("Orbis", e.Error(), true)
		return
	}
	if running := host.RunningInstance(d, host.LocalPort); running.URL != "" {
		if running.NativeHost {
			winlocal.Dialog("Orbis", "O servidor do Orbis nativo já está ativo. Reabra a interface nativa em vez do navegador.", false)
			return
		}
		if running.Version != host.Version {
			old := running.Version
			if old == "" {
				old = "anterior"
			}
			winlocal.Dialog("Orbis — Servidor de outra versão", "O servidor "+old+" ainda está ativo. Você abriu o Orbis "+host.Version+". Salve as alterações e use Configurações → Encerrar servidor local. Feche a janela antiga e abra novamente este executável. Seus dados permanecem na pasta selecionada.", false)
			return
		}
		if launch(d, running.URL) != nil {
			winlocal.Dialog("Orbis", "Abra "+running.URL+" no seu navegador.", false)
		}
		return
	}
	release, e := winlocal.SingleInstance("Host")
	if e != nil {
		winlocal.Dialog("Orbis", "O servidor já está iniciando. Aguarde um instante e abra o Orbis novamente.", false)
		return
	}
	defer release()
	runtimeDir, e := host.ExtractPayload(d, payload)
	if e != nil {
		winlocal.Dialog("Orbis", "Falha ao preparar o ambiente local: "+e.Error(), true)
		return
	}
	phpDir := filepath.Join(runtimeDir, "php")
	phpArgs := []string{"-n", "-d", "display_errors=0", "-d", "log_errors=0", "-d", "memory_limit=256M", "-d", "post_max_size=6M", "-d", "upload_max_filesize=5M", "-d", "max_execution_time=0"}
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt)
	defer cancel()
	i, e := host.Start(ctx, d, runtimeDir, filepath.Join(phpDir, "php.exe"), phpArgs, host.PrivateAddresses(), host.LocalPort, host.LANPort)
	if e != nil {
		msg := "Não foi possível iniciar o ambiente local.\n" + e.Error()
		if strings.Contains(e.Error(), "PHP") {
			msg += "\n\nSe o Visual C++ Redistributable x64 (Microsoft) estiver ausente, instale-o e abra Orbis novamente."
		}
		winlocal.Dialog("Orbis", msg, true)
		return
	}
	appURL := i.LocalURL
	if i.TeamURL != "" {
		appURL = i.TeamURL
	}
	if launch(d, appURL) != nil {
		winlocal.Dialog("Orbis", "Abra "+appURL+" no seu navegador.", false)
	}
	if e = i.Wait(ctx); e != nil && ctx.Err() == nil {
		winlocal.Dialog("Orbis", "O servidor local encerrou. Abra Orbis novamente para reconectar.", true)
	}
}
