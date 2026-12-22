package host

// Exit codes are part of the native companion control protocol.
const (
	HeadlessOK         = 0
	HeadlessError      = 2
	HeadlessConflict   = 3
	HeadlessNotRunning = 4
	HeadlessBusy       = 5
)

// ClassifyHeadless refuses to attach to other installations, mismatched
// versions, or an old browser-service build with the same API version.
func ClassifyHeadless(r RunningHost) int {
	if r.URL == "" {
		return HeadlessNotRunning
	}
	if r.Version != Version || !r.NativeHost {
		return HeadlessConflict
	}
	return HeadlessOK
}
