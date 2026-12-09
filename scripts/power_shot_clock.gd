extends RefCounted
## Monotonic per-turn clock. An inactive deadline is never advanced by menu/animation/bot time.
const OPTIONS := [5, 10, 15]
const DEFAULT_SECONDS := 10
const USEC := 1000000
var budget_us := 0
var remaining_us := 0
var deadline_us := -1


static func valid_seconds(seconds: int) -> int:
	return seconds if seconds in OPTIONS else DEFAULT_SECONDS


func reset(seconds: int) -> void:
	budget_us = seconds * USEC
	remaining_us = budget_us
	deadline_us = -1


func resume(now: int) -> void:
	if deadline_us < 0 and budget_us > 0:
		deadline_us = now + remaining_us


func pause(now: int) -> void:
	remaining_us = left_us(now)
	deadline_us = -1


func left_us(now: int) -> int:
	return clampi(deadline_us - now, 0, budget_us) if deadline_us >= 0 else remaining_us


func seconds_left(now: int) -> int:
	return ceili(float(left_us(now)) / float(USEC))


func expired(now: int) -> bool:
	return deadline_us >= 0 and now >= deadline_us
