package core

import (
	"runtime"
	"runtime/debug"
)

// ApplyMemoryLimits configures Go GC and soft memory limits.
// Critical for iOS NetworkExtension where the OS enforces a ~50MB jetsam ceiling.
func ApplyMemoryLimits(limitBytes int64, gcPercent int) {
	if gcPercent > 0 {
		debug.SetGCPercent(gcPercent)
	}
	if limitBytes > 0 {
		debug.SetMemoryLimit(limitBytes)
	}
}

// ForceGC triggers garbage collection and aggressively returns unused memory to the OS.
func ForceGC() {
	runtime.GC()
	debug.FreeOSMemory()
}

// MemoryStatsBytes returns current Go heap allocation in bytes for telemetry/monitoring.
func MemoryStatsBytes() int64 {
	var m runtime.MemStats
	runtime.ReadMemStats(&m)
	return int64(m.Alloc)
}
