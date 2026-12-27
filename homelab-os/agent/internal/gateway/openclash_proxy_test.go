package gateway

import (
	"os"
	"testing"
)

func TestReadNikkiMixedProxyURLUsesOpenClashWhenEnabled(t *testing.T) {
	binDir := t.TempDir()
	installGatewayStub(t, binDir, "uci", `
case "$3" in
  openclash.config.enable) echo "1" ;;
  openclash.config.mixed_port) echo "7893" ;;
  openclash.@authentication\[0\].username) echo "oclashuser" ;;
  openclash.@authentication\[0\].password) echo "oclashpass" ;;
esac
`)
	t.Setenv("PATH", binDir+string(os.PathListSeparator)+os.Getenv("PATH"))
	u, err := ReadNikkiMixedProxyURL()
	if err != nil {
		t.Fatalf("ReadNikkiMixedProxyURL: %v", err)
	}
	if u.Host != "127.0.0.1:7893" || u.User.Username() != "oclashuser" {
		t.Fatalf("ReadNikkiMixedProxyURL = %v", u)
	}
	if pass, _ := u.User.Password(); pass != "oclashpass" {
		t.Fatal("OpenClash proxy password was not selected")
	}
}

func TestReadNikkiMixedProxyURLFallsBackToHTTPPortForOpenClash(t *testing.T) {
	binDir := t.TempDir()
	installGatewayStub(t, binDir, "uci", `
case "$3" in
  openclash.config.enable) echo "1" ;;
  openclash.config.mixed_port) echo "0" ;;
  openclash.config.http_port) echo "7890" ;;
  openclash.@authentication\[0\].username) echo "u" ;;
  openclash.@authentication\[0\].password) echo "p" ;;
esac
`)
	t.Setenv("PATH", binDir+string(os.PathListSeparator)+os.Getenv("PATH"))
	u, err := ReadNikkiMixedProxyURL()
	if err != nil {
		t.Fatalf("ReadNikkiMixedProxyURL: %v", err)
	}
	if u.Host != "127.0.0.1:7890" {
		t.Fatalf("expected OpenClash HTTP port fallback, got %v", u)
	}
}
