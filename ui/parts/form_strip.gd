class_name FormStrip
extends Control
## A team's latest results, oldest first, as small colored letters.

var results: Array = []
## How many are shown.
var most := 10


static func make(parent: Node, latest: Array, count := 10) -> FormStrip:
	var strip := FormStrip.new()
	strip.most = count
	strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	strip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	strip.tooltip_text = "Latest results, the newest on the right. O is a loss in overtime or a shootout."
	strip.show_results(latest)
	parent.add_child(strip)
	return strip


func show_results(latest: Array) -> void:
	results = latest.slice(maxi(latest.size() - most, 0))
	custom_minimum_size = Vector2(results.size() * (StatTable.FORM_MARK + 2), StatTable.FORM_MARK)
	queue_redraw()


func _draw() -> void:
	for i in results.size():
		StatTable.draw_mark(self, Vector2(i * (StatTable.FORM_MARK + 2), (size.y - StatTable.FORM_MARK) / 2), str(results[i]))