extends RefCounted
## 事件/日志/Toast 模块。
##
## P0 只提取 v1 已存在的两类输出并保持其数据结构不变：
##   - sim.logs：最新在前 {text, type, time}，最多 MAX_LOGS 条；
##   - sim.pending_toasts：{text, tone} 队列，由表现层消费。
##
## 未来扩展点（P2 G3 / P1 观察台）：
##   新系统通过 Events.log/toast 产生可读记录；若需要结构化事件总线或命令队列，
##   建议在 Sim 上新增独立的 `events` 队列字段并在本模块增加 emit()，
##   不要改动 logs/pending_toasts 的既有结构。

const MAX_LOGS := 30


static func log(sim, text: String, type: String = "info") -> void:
	sim.logs.push_front({"text": text, "type": type, "time": sim.format_clock()})
	if sim.logs.size() > MAX_LOGS:
		sim.logs.resize(MAX_LOGS)


static func toast(sim, text: String, tone: String = "info") -> void:
	sim.pending_toasts.append({"text": text, "tone": tone})
