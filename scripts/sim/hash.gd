extends RefCounted
## 小型确定性哈希（与网页版的 mulberry 风格 32 位哈希一致）。
##
## 仅用于世界生成/选址等确定性噪声，不用于运行时随机（运行时随机走 RNG 流）。
## 保持与 v1 的逐位一致：hash01(x, y, salt) 的返回值不能改变。


static func imul32(a: int, b: int) -> int:
	a &= 0xFFFFFFFF
	b &= 0xFFFFFFFF
	var a_low := a & 0xFFFF
	var a_high := (a >> 16) & 0xFFFF
	var b_low := b & 0xFFFF
	var b_high := (b >> 16) & 0xFFFF
	var low := a_low * b_low
	var high := ((a_high * b_low + a_low * b_high) << 16) & 0xFFFFFFFF
	return (low + high) & 0xFFFFFFFF


static func hash01(x: int, y: int, salt: int) -> float:
	var h: int = (imul32(x + 17, 0x27d4eb2d) ^
		imul32(y + 31, 0x165667b1) ^
		imul32(salt + 7, 0x9e3779b1) ^
		0x51ed270b) & 0xFFFFFFFF
	h = imul32(h ^ (h >> 15), 0x2c1b3c6d) & 0xFFFFFFFF
	h = imul32(h ^ (h >> 12), 0x297a2d39) & 0xFFFFFFFF
	h = (h ^ (h >> 15)) & 0xFFFFFFFF
	return float(h) / 4294967296.0


## 稳定字符串哈希（用于 RNG 流派生种子等；不依赖 Godot 版本实现）。
static func hash_string(text: String) -> int:
	var h: int = 2166136261
	for i in range(text.length()):
		h = h ^ (text.unicode_at(i) & 0xFFFFFFFF)
		h = imul32(h, 16777619)
	return h & 0xFFFFFFFF
