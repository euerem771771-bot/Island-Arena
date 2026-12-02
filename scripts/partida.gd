extends Node3D
const Mapa = preload("res://scripts/mapa.gd")
const Jogador = preload("res://scripts/jogador.gd")
const Camera = preload("res://scripts/camera_terceira_pessoa.gd")
const Coleta = preload("res://scripts/coleta_itens.gd")
const Interface = preload("res://scripts/interface_controles.gd")
var jogador = Jogador.new()
var coleta = Coleta.new()
var interface = Interface.new()
var tempo := 0.0
func _ready():
 add_child(Mapa.new())
 add_child(jogador)
 jogador.position.y = 1
 var camera = Camera.new()
 camera.alvo = jogador
 add_child(camera)
 camera.current = true
 coleta.alvo = jogador
 add_child(coleta)
 add_child(interface)
func _process(delta):
 jogador.direcao_toque = interface.direcao()
 if coleta.pontos < 24:
  tempo += delta
  interface.placar.text = "Cristais: %d/24 | Tempo: %ds" % [coleta.pontos,int(tempo)]
 else:
  interface.placar.text = "Desafio concluído! Tempo: %ds" % int(tempo)
