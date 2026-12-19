class_name Confirm
extends RefCounted
## Confirmación antes de lo que borra avance (pedido del usuario, 2026-12-18): borrar o cambiar el
## programa por el de ejemplo, descartar cambios del robot, reiniciar la temporada, cargar un
## respaldo, restablecer los controles, reiniciar o salir de un partido.


## Pregunta `message`; si se acepta corre `action`. Devuelve el diálogo (para las pruebas).
static func ask(parent: Node, message: String, yes_text: String, action: Callable) -> ConfirmationDialog:
	var dialog := ConfirmationDialog.new()
	dialog.title = parent.tr("CONFIRM_TITLE")
	dialog.dialog_text = message
	dialog.dialog_autowrap = true
	dialog.min_size = Vector2i(520, 0)
	dialog.ok_button_text = yes_text
	dialog.cancel_button_text = parent.tr("CONFIRM_CANCEL")
	dialog.process_mode = Node.PROCESS_MODE_ALWAYS  # también con el partido en pausa
	dialog.exclusive = true
	dialog.confirmed.connect(func() -> void:
		action.call()
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	parent.add_child(dialog)
	dialog.popup_centered()
	dialog.get_cancel_button().call_deferred("grab_focus")  # Enter por error no borra nada
	return dialog
