//go:build !windows

package host

func newTeamStore(string) teamStore { return disabledTeamStore{} }
