extends ConfirmationDialog

signal start_host(address: String, port: int, key: String)
signal join_host(address: String, port: int, key: String)
signal end_session

var _mode := OptionButton.new()
var _address := LineEdit.new()
var _port := SpinBox.new()
var _key := LineEdit.new()

func _ready() -> void:
	title = "Совместная игра / Co-op"
	ok_button_text = "Подключить / Connect"
	cancel_button_text = "Закрыть / Close"
	var fields := VBoxContainer.new()
	add_child(fields)
	_mode.add_item("Создать игру / Host")
	_mode.add_item("Подключиться / Join")
	_mode.item_selected.connect(_mode_changed)
	fields.add_child(_mode)
	_address.text = "127.0.0.1"
	_address.placeholder_text = "Адрес / Address"
	fields.add_child(_address)
	_port.min_value = 1024
	_port.max_value = 65535
	_port.value = 27862
	fields.add_child(_port)
	_key.placeholder_text = "Пароль комнаты / Room password"
	_key.secret = true
	_key.max_length = 64
	fields.add_child(_key)
	var leave := Button.new()
	leave.text = "Завершить сетевой сеанс / Leave"
	leave.pressed.connect(func(): end_session.emit(); hide())
	fields.add_child(leave)
	confirmed.connect(_confirm)
	_mode_changed(0)

func _mode_changed(i: int) -> void:
	_address.tooltip_text = "Локальный IP этого ПК / This PC's address" if i == 0 else "Адрес хоста / Host address"

func _confirm() -> void:
	if _mode.selected == 0:
		start_host.emit(_address.text.strip_edges(), int(_port.value), _key.text)
	else:
		join_host.emit(_address.text.strip_edges(), int(_port.value), _key.text)

