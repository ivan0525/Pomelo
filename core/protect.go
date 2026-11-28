package core

import (
	"fmt"
	"syscall"

	"github.com/metacubex/mihomo/component/dialer"
)

// SocketProtector is implemented by Android's VpnService (calling VpnService.protect(fd))
// to prevent outbound proxy sockets from looping back into the TUN interface.
// Compatible with gomobile bind.
type SocketProtector interface {
	Protect(fd int) bool
}

// RegisterSocketProtector installs or clears the mihomo dialer socket hook.
func RegisterSocketProtector(protector SocketProtector) {
	if protector == nil {
		dialer.DefaultSocketHook = nil
		return
	}
	dialer.DefaultSocketHook = func(network, address string, conn syscall.RawConn) error {
		var protectErr error
		ctrlErr := conn.Control(func(fd uintptr) {
			if !protector.Protect(int(fd)) {
				protectErr = fmt.Errorf("protect socket fd %d failed", fd)
			}
		})
		if ctrlErr != nil {
			return ctrlErr
		}
		return protectErr
	}
}
