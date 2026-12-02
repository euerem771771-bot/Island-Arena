# Island Arena

Battle royale em terceira pessoa na Baía do Farol. Uma sala privada aceita de 2 a 8 jogadores. O anfitrião cria a sala, compartilha o código e inicia a rodada. O último sobrevivente vence. A ilha conta com coberturas, recargas e kits de cura coletados por proximidade. Quem é eliminado pode acompanhar os sobreviventes.

- **Android:** arraste na região inferior esquerda para andar, deslize no lado direito para girar a câmera e segure **Disparo** para atacar.
- **PC:** use WASD ou setas para andar, arraste com o botão direito para girar a câmera e pressione Espaço ou botão esquerdo para disparar.
- Os ajustes gráficos, sensibilidade, tamanho e posição dos controles são salvos no dispositivo.

## Desenvolvimento

Abra o projeto com Godot 4.3. O fluxo **Android APK** no GitHub Actions exporta e assina o APK de teste e publica o artefato `IslandArena-Android`.

O servidor usa Node.js 22 ou superior. Ele controla movimento, coberturas, recarga, dano, inventário, zona segura e resultados. As salas ficam em memória e expiram quando vazias. A porta padrão é 8080 e pode ser alterada por `PORT`. O serviço responde em `/health` e recebe a conexão WebSocket em `/play`.

```sh
npm --prefix server ci
npm --prefix server test
npm --prefix server start
godot --path . -- --server=ws://127.0.0.1:8080/play
```

O APK usa `wss://island-arena-771.onrender.com/play` por padrão.

Com o servidor local em execução, teste o fluxo do cliente com dois jogadores e toques simulados:

```sh
godot --headless --path . --script tests/client_smoke.gd -- --server=ws://127.0.0.1:8080/play
```

## Modos e controles

- **BR Solo, Dupla e Squad** são selecionáveis na tela inicial. Nas variantes em equipe, o servidor distribui os participantes e protege aliados do fogo amigo. O último grupo vivo vence.
- **Contra Squad casual** é disputado em duas equipes. A primeira a vencer três rodadas ganha, com limite de sete rodadas. As rodadas usam o setor central da ilha e dão uma carga inicial igual para todos.
- **Buscar partida** entra na fila do modo selecionado. A partida pública começa automaticamente com oito jogadores. **Criar sala** abre uma sala privada com senha opcional, compartilhada junto ao código.
- **Treinamento** abre uma sessão individual online com três alvos que reaparecem e carga ilimitada.
- **Corrida, salto e agachamento** têm controles na tela. No teclado, use Shift, E e Ctrl. A corrida consome energia, recuperada ao parar de correr.
- O ajuste de FPS limita a renderização no cliente e respeita a taxa de atualização informada pelo sistema. A taxa efetiva depende do dispositivo.
- A reconexão usa um token temporário e reserva a vaga por 30 segundos após a desconexão ser detectada. A sessão depende da instância do servidor ficar ativa.

## Baía do Farol expandida

O cliente 0.2.0 usa o protocolo 3. Salas e filas da versão anterior continuam separadas para que todos os jogadores de cada partida vejam o mesmo mapa. No BR, os grupos surgem em setores afastados da ilha ampliada. Quatro casas têm portas abertas, vãos de janela, escada e segundo andar. Contra Squad continua concentrado na arena central.

As partidas têm 12 segundos para escolher um equipamento no arsenal. Há 11 armas fictícias e 450 créditos por rodada. Cada jogador equipa uma arma; trocar durante a preparação devolve o valor da anterior. O treinamento também permite trocar de arma. Use **Mira** para aproximar a câmera e **Kit** para se curar em 1,7 segundo. Caminhar, saltar ou disparar cancela a cura antes de consumir o item. Os números de acerto aparecem em vermelho para cabeça e amarelo para corpo.

## Mira e câmera

Use **Mira** para alternar entre ponto vermelho, 2×, 4×, precisão e câmera padrão. Segure **Olhar** e arraste para observar os arredores sem mudar o rumo da mira. No PC, segure Alt e arraste com o botão direito. O FOV pode ser ajustado de 50 a 95 graus.

As sete sensibilidades usam uma escala de 0 a 200 e são salvas no aparelho. Geral controla a câmera aberta; Mira padrão regula o arrasto durante disparos nessa visão. Os outros perfis se aplicam à lente ou à olhadinha. A assistência ajustável reduz suavemente a velocidade do arrasto perto de um oponente visível. O servidor valida cada trajetória e classifica os acertos em cabeça, peito e membros. O treinamento oferece alvos estático, lateral e com variação de altura.

```sh
godot --headless --path . --script tests/aim_smoke.gd
```
