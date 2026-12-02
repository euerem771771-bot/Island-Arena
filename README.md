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
