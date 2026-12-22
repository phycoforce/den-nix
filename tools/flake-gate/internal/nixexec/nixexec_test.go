package nixexec

import (
	"slices"
	"strings"
	"testing"
)

func TestDryRunArgs_FlakeConfigIsOptIn(t *testing.T) {
	got := strings.Join(dryRunArgs(DryRunOptions{Toplevel: ".#x"}), " ")
	if want := "build .#x --dry-run --log-format raw --no-write-lock-file"; got != want {
		t.Fatalf("got %q, want %q", got, want)
	}
	if args := dryRunArgs(DryRunOptions{Toplevel: ".#x", AcceptFlakeConfig: true}); !slices.Contains(args, "--accept-flake-config") {
		t.Fatalf("args = %v, want --accept-flake-config", args)
	}
}

func TestDryRunArgs_OverrideBeatsAcceptedFlakeConfig(t *testing.T) {
	// nix takes the last assignment, so the override must follow the flag.
	args := dryRunArgs(DryRunOptions{
		Toplevel: ".#x", AcceptFlakeConfig: true, Store: "/tmp/s",
		SubstitutersOverride: []string{"https://a", "https://b"},
		ExtraArgs:            []string{"--override-input", "nixpkgs", "x"},
	})
	want := "build .#x --dry-run --accept-flake-config --log-format raw --no-write-lock-file --store /tmp/s" +
		" --option accept-flake-config false --option substituters https://a https://b --override-input nixpkgs x"
	if got := strings.Join(args, " "); got != want {
		t.Fatalf("got  %q\nwant %q", got, want)
	}
	if i := slices.Index(args, "substituters"); args[i+1] != "https://a https://b" {
		t.Fatalf("substituters must be one argument, got %q", args[i+1])
	}
}
