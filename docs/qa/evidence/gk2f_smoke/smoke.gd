extends Node2D


func _ready() -> void:
	var smoke_label := get_node_or_null("SmokeLabel") as Label
	if smoke_label == null:
		push_error("GK2F_R0_SMOKE_FAIL: SmokeLabel missing or not a Label")
		get_tree().quit(1)
		return
	print("GK2F_R0_SMOKE_OK root=%s label=%s text=%s" % [get_class(), smoke_label.get_class(), smoke_label.text])
