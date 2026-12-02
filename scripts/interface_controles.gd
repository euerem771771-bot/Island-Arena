extends CanvasLayer
var botoes := {}
var placar: Label
func _ready():
 var tela = Control.new()
 add_child(tela)
 tela.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 tela.mouse_filter = Control.MOUSE_FILTER_IGNORE
 placar = Label.new()
 tela.add_child(placar)
 placar.position = Vector2(20,20)
 var painel = GridContainer.new()
 painel.columns = 3
 tela.add_child(painel)
 painel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
 painel.offset_left = 20
 painel.offset_top = -180
 for nome in ["","↑","","←","↓","→"]:
  if nome == "":
   painel.add_child(Control.new())
   continue
  var b = Button.new()
  b.text = nome
  b.custom_minimum_size = Vector2(72,72)
  painel.add_child(b)
  botoes[nome] = b
func direcao() -> Vector2:
 return Vector2(float(botoes["→"].button_pressed)-float(botoes["←"].button_pressed),float(botoes["↓"].button_pressed)-float(botoes["↑"].button_pressed))
