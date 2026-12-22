class_name BakeStep
extends RefCounted
## Suivi d'une étape de chargement : des comptes réels, jamais du temps.
## Utilisable depuis un fil ; le signal n'est émis que sur le fil principal
## (les comptes faits dans un fil sont relevés par le chargeur à chaque image).

signal changed

var _mutex := Mutex.new()
var _total := 0
var _done := 0
var _error := ""


func set_total(n: int) -> void:
	_mutex.lock()
	_total = maxi(n, 0)
	_mutex.unlock()
	_notify()


func advance(n := 1) -> void:
	_mutex.lock()
	_done += maxi(n, 0)
	_mutex.unlock()
	_notify()


## Marque l'étape en échec ; le chargement continue.
func fail(reason: String) -> void:
	_mutex.lock()
	_error = reason
	_mutex.unlock()


func error() -> String:
	_mutex.lock()
	var reason := _error
	_mutex.unlock()
	return reason


## Part faite, de 0 à 1 ; reste à 0 tant qu'aucun total n'est annoncé.
func ratio() -> float:
	_mutex.lock()
	var value := 0.0 if _total == 0 else minf(float(_done) / _total, 1.0)
	_mutex.unlock()
	return value


func _notify() -> void:
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		changed.emit()
