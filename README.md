# Gravity para Roku

Cliente Roku (SceneGraph + BrightScript, FHD) para o servidor de streaming caseiro **Gravity**.
Instalação por sideload (modo desenvolvedor).

> **Status: etapas 1, 2 e 3 concluídas**
> - Etapa 1: estrutura, ApiClient/adaptador Gravity, tela de servidor, login, home e configurações.
> - Etapa 2: catálogo (Filmes, Séries, Novelas, Categorias), detalhes de filme e de série,
>   player com progresso, legendas, áudio e próximo episódio.
> - Etapa 3: TV ao vivo (grupos, canais, guia, proxy com reserva no link direto) e busca.

## Estrutura

```
roku-app/
├── manifest                      # título, versão, ícones, splash, ui_resolutions=fhd
├── source/main.brs               # cria a cena, campos globais e loop de eventos
├── components/
│   ├── MainScene.xml/.brs        # pilha de telas, toast, diálogo de saída, sessão expirada
│   ├── api/                      # CAMADA DE API (roda só em Task)
│   │   ├── ApiTask.xml/.brs      # Task genérica: executa 1 operação do ApiClient
│   │   ├── ApiClient.brs         # contrato: operações + modelos internos; escolhe o adaptador
│   │   ├── GravityAdapter.brs    # Gravity: transporte tRPC/REST, login, home, catálogo, progresso
│   │   ├── GravityPlayback.brs   # Gravity: detalhes, temporadas, reprodução, heartbeat
│   │   ├── GravityLive.brs       # Gravity: canais, guia, proxy IPTV, busca
│   │   └── Http.brs              # roUrlTransfer, timeout 15 s, HTTPS, cookies
│   ├── content/
│   │   ├── MediaContent.xml      # ContentNode de item (filme/série/canal/placeholder)
│   │   └── RowContent.xml        # ContentNode de fileira (com carga sob demanda)
│   ├── lib/
│   │   ├── Utils.brs             # tipos, conversões, formatação, URLs
│   │   ├── Storage.brs           # registro: servidor, cookies, usuário, histórico local
│   │   ├── Ui.brs                # Api_run/Api_take, navegação, toast, fontes
│   │   └── Content.brs           # modelos internos -> ContentNodes
│   ├── screens/
│   │   ├── BaseScreen.xml        # campos params + lifecycle (show/hide/close)
│   │   ├── BootScreen.*          # valida servidor e sessão (auth.me)
│   │   ├── ServerScreen.*        # endereço do servidor com teclado na tela
│   │   ├── LoginScreen.*         # usuário/senha
│   │   ├── HomeScreen.*          # banner + menu + fileiras
│   │   ├── CatalogScreen.*       # grade paginada: filmes, séries, novelas, categoria
│   │   ├── CategoriesScreen.*    # lista de categorias
│   │   ├── MovieDetailsScreen.*  # detalhes do filme + elenco + "Você também pode gostar"
│   │   ├── SeriesDetailsScreen.* # série/novela: temporadas e episódios
│   │   ├── PlayerScreen.*        # vídeo, progresso, legendas, áudio, próximo episódio
│   │   ├── LiveTvScreen.*        # TV ao vivo: grupos à esquerda, canais à direita
│   │   ├── LivePlayerScreen.*    # player HLS, cima/baixo troca de canal
│   │   ├── SearchScreen.*        # busca com teclado na tela
│   │   └── SettingsScreen.*      # trocar servidor / trocar usuário
│   └── widgets/
│       ├── ActionButton.*        # botão focável
│       ├── FormField.*           # campo de formulário
│       ├── KeyboardInput.*       # DynamicKeyboard (fallback: Keyboard)
│       ├── KeyboardOverlay.*     # teclado em sobreposição
│       ├── TopMenu.*             # menu superior
│       ├── HeroBanner.*          # destaques com rotação e indicador de páginas
│       ├── PosterItem.*          # item de fileira: pôster, selos, nota, episódios, progresso
│       ├── CategoryItem.*        # bloco de categoria
│       ├── EpisodeItem.*         # linha de episódio
│       ├── TrackMenu.*           # menu de áudio e legendas do player
│       ├── NextEpisodeOverlay.*  # contagem regressiva de 10 s
│       ├── ChannelItem.*         # linha de canal: logo, nome, grupo, programação
│       ├── LoadingIndicator.*    # spinner
│       └── ErrorView.*           # erro com "Tentar de novo" e "Configurações"/"Voltar"
├── images/                       # ícones, splash, gradientes (placeholders gerados)
├── docs/backend-listInProgress.md # sugestão de endpoint para o "Continuar assistindo"
├── scripts/
│   ├── package.ps1 / package.sh  # gera out/gravity-roku.zip
│   └── deploy.ps1 / deploy.sh    # empacota e instala direto na Roku
└── tools/generate_images.py      # regenera os PNGs placeholder (Pillow)
```

### Arquitetura da API

As telas nunca conhecem endpoints. Elas chamam `Api_run("home.sections", params, "callback")`,
que cria um `ApiTask`; a Task chama `ApiClient_execute`, que repassa ao adaptador do tipo de
servidor salvo (`serverType`, padrão `gravity`). O adaptador devolve **modelos internos**
(MediaItem, Channel, Section, User, Progress — documentados no topo de `ApiClient.brs`).
Para suportar outro servidor: criar `OutroAdapter.brs` com as mesmas operações, incluí-lo em
`ApiTask.xml` e registrá-lo em `ApiClient_execute`.

Sessão: o cookie de login é capturado de todos os `Set-Cookie` (`GetResponseHeadersArray`),
salvo no registro e enviado em **todas** as requisições. Qualquer resposta 401
(`not_authenticated`/`UNAUTHORIZED`) faz a cena voltar ao login automaticamente.

## Gerar o pacote

Windows (PowerShell):
```powershell
powershell -ExecutionPolicy Bypass -File scripts\package.ps1
```
Linux/macOS:
```sh
sh scripts/package.sh
```
Saída: `out/gravity-roku.zip`.

## Instalar pelo modo desenvolvedor

1. **Ativar o modo desenvolvedor** na Roku: no controle, pressione
   `Home` 3x, `Cima` 2x, `Direita`, `Esquerda`, `Direita`, `Esquerda`, `Direita`.
2. Anote o IP mostrado, aceite o contrato, defina uma senha (usuário fixo: `rokudev`).
   A Roku reinicia.
3. No computador (mesma rede), abra `http://IP_DA_ROKU` e entre com `rokudev` + senha.
4. Em **Upload**, escolha `out/gravity-roku.zip` e clique em **Install**.
   O app abre na TV e fica no menu como "Gravity (dev)".

Ou direto pelo script:
```powershell
powershell -ExecutionPolicy Bypass -File scripts\deploy.ps1 -RokuIp 192.168.0.50 -Password SENHA
```
```sh
ROKU_IP=192.168.0.50 ROKU_PASS=SENHA sh scripts/deploy.sh
```
Só é possível ter um app sideload por vez; um novo upload substitui o anterior.

## Depurar pelo telnet (porta 8085)

```sh
telnet IP_DA_ROKU 8085
```
(Windows: ative o "Cliente Telnet" em Recursos do Windows ou use PuTTY no modo Raw/Telnet, porta 8085.)

- O console mostra os `print`. Com `bs_const=DEBUG=true` no manifest, o app registra cada
  requisição: `[Gravity] GET http://...`, `[Gravity] HTTP 200 ...`, timeouts e erros de rede.
- Em caso de crash aparece `BrightScript Debugger>` com arquivo e linha. Comandos úteis:
  `bt` (pilha), `var` (variáveis locais), `cont` (continuar), `step`/`over`, `exit` (sai).
- Porta **8080** (`telnet IP 8080`): console de depuração do SceneGraph — `sgnodes all`
  (árvore de nós), `sgnodes roots`, `chanperf` (CPU/memória), `loaded_textures` (memória de imagens).
- Para silenciar os logs, troque para `bs_const=DEBUG=false`.

## Testes da etapa 1

**Servidor**
- [ ] 1ª abertura mostra a tela "Endereço do servidor" com `http://` preenchido.
- [ ] Endereço sem `http://` (ex.: `177.190.242.228:3000`) é completado automaticamente.
- [ ] Endereço inválido (ex.: `abc def`) mostra "Endereço inválido".
- [ ] IP sem servidor / porta errada: mensagem de servidor offline em até 15 s.
- [ ] Endereço que responde mas não é Gravity (ex.: o roteador): "não parece ser um servidor Gravity".
- [ ] Endereço correto: segue para o login. Botão Play conecta direto do teclado.
- [ ] HTTPS (se houver) funciona.

**Login e sessão**
- [ ] Senha errada mostra a mensagem do servidor (ou "Usuário ou senha incorretos").
- [ ] Usuário suspenso (403) mostra a mensagem de suspensão.
- [ ] Login correto abre a Home; fechar e reabrir o app entra direto (sessão salva).
- [ ] Invalidar a sessão no servidor e reabrir: volta para o login.
- [ ] Configurações → Trocar usuário: faz logout e volta ao login.
- [ ] Configurações → Trocar servidor: Cancelar volta; outro servidor limpa a sessão.
- [ ] Servidor desligado ao abrir: tela de erro com "Tentar de novo" e "Configurações".

**Home**
- [ ] Banner com 7 destaques, troca a cada 8 s, indicador de páginas, nota, ano, sinopse.
- [ ] Esquerda em "Assistir" = destaque anterior; direita em "Mais Informações" = próximo.
- [ ] Fundo troca com transição suave, sem piscar.
- [ ] Baixo: as fileiras sobem; Cima na 1ª fileira volta ao banner; Voltar volta ao banner.
- [ ] Cima no banner vai ao menu; Voltar no menu pede confirmação para sair.
- [ ] Fileiras: Adicionados Recentemente, (TV Ao Vivo, se ativo), Séries em alta, Séries, Novelas, categorias.
- [ ] Categorias carregam só ao se aproximar (ver no telnet as requisições aparecendo ao rolar).
- [ ] Categorias vazias somem.
- [ ] Pôsteres com selo de resolução, nota e "N EPISÓDIOS" nas séries; sem pôster mostra o título.
- [ ] Menu → Configurações abre e Voltar retorna à Home com o foco no mesmo lugar.
- [ ] `chanperf` (porta 8080) estável ao rolar todas as fileiras.

## Testes da etapa 2

**Catálogo**
- [ ] Menu → Filmes: grade de 7 colunas; ao rolar perto do fim carrega mais 30 ("Carregando mais...").
- [ ] O fim da lista para de carregar (última página com menos de 30) e o contador fica sem "+".
- [ ] Menu → Séries e → Novelas: mesma paginação; selos de "N EPISÓDIOS".
- [ ] Menu → Categorias: blocos; escolher um abre a grade só daquela categoria.
- [ ] Voltar em qualquer grade retorna com o foco no mesmo item.

**Detalhes do filme** (Home → um filme → OK, ou "Mais Informações" no banner)
- [ ] Fundo, título, título original (se diferente), nota, ano, duração, qualidade, categoria.
- [ ] Gêneros, sinopse, Direção, "Áudio: Português, Inglês", "Legendas: ...".
- [ ] Elenco com fotos pequenas (URLs w92).
- [ ] Filme nunca visto: só "Assistir". Visto pela metade: "Continuar de MM:SS" + "Começar do início".
- [ ] Baixo leva a "Você também pode gostar" (a tela rola); OK abre outro filme.

**Série / novela**
- [ ] Nota, ano, "N temporadas", "N episódios", status traduzido (Finalizada / Em Produção / Cancelada).
- [ ] Abas de temporada: mover para os lados troca a lista após ~0,5 s; OK desce para os episódios.
- [ ] Episódios com miniatura, número, título, duração, sinopse, barra de progresso e "ASSISTIDO".
- [ ] Botão principal: "Assistir T1:E1" ou "Continuar T1:E3" conforme o progresso.

**Player**
- [ ] Filme toca em até alguns segundos (MP4); "Continuar" retoma do ponto salvo.
- [ ] "Começar do início" ignora o progresso.
- [ ] Telnet: `saveProgress` a cada 10 s; `addToHistory` + `POST /api/heartbeat` a cada 30 s.
- [ ] Passar de 90%: `markCompleted` aparece uma vez no telnet.
- [ ] Seta para cima (ou ✱): menu de Áudio e Legendas; trocar o idioma do áudio funciona.
- [ ] Filme com legenda "forced" (ex.: Teoria da Conspiração, 139025): legenda forçada já ativa.
- [ ] Escolher "Português" (legenda completa) e "Desligadas" funciona.
- [ ] Voltar: sai do player; no telnet aparece o heartbeat com `stopped`; a Home mostra
      "Continuar assistindo" com a barra de progresso.
- [ ] Episódio até o fim: contagem de 10 s → próximo episódio; no último da temporada passa para a próxima.
- [ ] "Cancelar" na contagem volta para a série; a lista mostra o episódio como ASSISTIDO.
- [ ] Desligar o servidor durante o vídeo: mensagem de erro com "Tentar de novo" (retoma do ponto) e "Voltar".
- [ ] Ao sair do player, a configuração de legendas da Roku volta a ser a que era antes.

## Testes da etapa 3

**TV ao vivo** (Menu → TV Ao Vivo)
- [ ] Grupos à esquerda ("Todos" + grupos com a quantidade de canais); mover entre eles filtra os canais.
- [ ] Canais com logo, nome e grupo. Logos SVG (ex.: Canal UOL) mostram as iniciais no lugar.
- [ ] Sem programação no servidor (hoje é o caso), a área de "AGORA / A SEGUIR" fica vazia sem quebrar a tela.
- [ ] OK em um canal: toca em poucos segundos; aparece a faixa com logo, nome, "3 / 25" e grupo.
- [ ] Cima/baixo troca de canal (a troca espera 0,6 s, dá para pular vários de uma vez); OK mostra/oculta a faixa.
- [ ] Telnet: `GET .../api/iptv-proxy/proxy?url=...&userId=...` ao entrar e `POST .../close-session` ao trocar e ao sair.
- [ ] Canal com proxy quebrado: o telnet mostra "proxy falhou; tentando o link direto do canal" e o canal toca.
- [ ] Canal fora do ar: mensagem "Canal indisponível" com "Tentar de novo" e "Voltar"; cima/baixo ainda troca de canal.
- [ ] Se `tvLivePanel.enabled` for ativado no servidor, a Home ganha uma fileira por grupo com `showInHome`
      (título = `homeSectionLabel` ou "TV Ao Vivo • grupo"); OK num canal abre o player com os canais da fileira.

**Busca** (Menu → Busca, ou tecla ✱ na Home)
- [ ] Digitar 1 letra: "Digite pelo menos 2 letras".
- [ ] Digitar "matrix": cerca de 0,4 s depois aparece a fileira "Filmes (4)"; uma única requisição tRPC no telnet.
- [ ] "banshee" mostra "Séries (1)"; texto sem resultado mostra "Nada encontrado".
- [ ] Digitar rápido não gera uma requisição por letra (só depois da pausa); resultados antigos não sobrescrevem os novos.
- [ ] Direita no teclado vai para os resultados; Esquerda/Voltar volta ao teclado; OK abre os detalhes.

## Limitações conhecidas / pontos a validar no aparelho

- **Imagens e cookie**: o nó `Poster` da Roku não permite enviar headers. Se um dia o servidor
  exigir login também para `/uploads` (pôsteres), as imagens deixarão de carregar; a solução é
  o servidor liberar as imagens ou aceitar um token na URL. Vídeo e API enviam o cookie normalmente.
- Os formatos dos endpoints foram conferidos no servidor real em 16/11/2026, sem login e com login.
  Pontos confirmados:
  - Cookie de sessão: `app_session_id`.
  - Progresso: `{currentTime, totalDuration, completed: 0|1, lastWatchedAt}`.
  - `videos.getWatchHistory(<limite>)`: a entrada é um número puro.
  - Mutations sem sessão respondem **500 "Not authenticated"** (não 401). O app trata essa resposta como sessão expirada.
- "Continuar assistindo" usa, nesta ordem:
  1. `watchProgress.listInProgress`, se existir no servidor.
  2. `videos.getWatchHistory`: histórico do servidor, que vale para todos os aparelhos.
  3. O histórico local da Roku.
- Legendas: o WebVTT do servidor usa tempos no formato `MM:SS.mmm` (sem hora), que é válido no padrão.
  Se a Roku não mostrar a legenda, esse é o primeiro ponto a verificar.
- Para ativar uma legenda, o app liga as legendas da Roku (`globalCaptionMode = On`) durante o vídeo e
  restaura a configuração original ao sair do player.
- A seta para cima ou a tecla ✱ abrem o menu de áudio e legendas. Em alguns modelos, a ✱ abre o menu do
  próprio sistema, que também permite trocar áudio e legendas.
- TV ao vivo:
  - O proxy foi testado em 16/11/2026 com Chroma TV e TV Passo Fundo. Ele reescreve variantes e
    segmentos como `/api/iptv-proxy/...` (caminho absoluto no servidor) e funcionou.
  - Dois canais apontam para um IP sem playlist HLS (Telecine Action, TV Globo Brasília). Esses
    dependem do que o proxy entrega e podem não tocar.
  - Ao usar o link direto, o cookie da sessão **não** é enviado ao site do canal, por privacidade.
  - Ao sair, o app avisa o servidor com `close-session`.
- A busca do servidor também procura na sinopse: "ma" traz títulos que não têm "ma" no nome.
- O JSON é lido com `ParseJson(texto, "i")` (chaves sem diferenciar maiúsculas), disponível nas versões
  atuais do Roku OS.
