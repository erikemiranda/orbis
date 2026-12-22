//go:build !windows

package host

import "os/exec"

func configureProcess(c *exec.Cmd) {}
