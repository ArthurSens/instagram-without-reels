# Intervalo

Cliente independente para iPhone que abre o Instagram Web no Direct e filtra os Reels no aparelho. A barra do app usa SwiftUI. Conversas, Stories, perfis e publicações são exibidos pelo próprio site do Instagram em uma `WKWebView`.

## Rodar no iPhone

Em um Mac com Xcode 15 ou superior, abra o projeto e escolha o esquema **Intervalo**. Use uma versão do Xcode compatível com o iOS do seu aparelho. O alvo mínimo é iOS 17.

```sh
git clone https://github.com/ArthurSens/instagram-without-reels.git
cd instagram-without-reels
git switch ios/safari-mode
open Intervalo.xcodeproj
```

1. Para testar no simulador, selecione um iPhone no Xcode e pressione **⌘R**.
2. Para instalar no aparelho, selecione o **projeto** Intervalo no Xcode e abra **Build Settings → All**. Defina `INTERVALO_BUNDLE_ID` com seu identificador exclusivo. Se já instalou o app, mantenha o identificador usado antes. Em **Signing & Capabilities**, escolha o mesmo **Team** nos alvos **Intervalo** e **SafariBlocker**. Confira se o identificador da extensão é o do app com o sufixo `.Reels`. Se o iPhone solicitar, habilite o Modo de Desenvolvedor.
3. Selecione o iPhone como destino e pressione **⌘R**. Entre pelo formulário do Instagram. O login via Facebook pode exigir navegação entre domínios que o app bloqueia.

O projeto usa um pacote Swift local. Não há servidor ou chave de API para configurar. O app não modifica a instalação oficial do Instagram.

## Se o login pedir uma chave de acesso

O site pode pedir uma chave de acesso que a janela principal não consegue usar. A Apple exige [domínios associados para passkeys em WKWebView](https://developer.apple.com/documentation/authenticationservices/supporting-passkeys). O Intervalo não tem essa associação com o Instagram.

1. Abra **Mais opções → Modo Safari → Abrir página de login**. Essa opção experimental usa a [janela do Safari](https://developer.apple.com/documentation/safariservices/sfsafariviewcontroller) dentro do app. Confira o domínio antes de entrar. O Intervalo não recebe a chave, os códigos nem a sessão dessa janela.
2. Se o iOS mostrar um QR, só use um aparelho próximo que já tenha a chave da conta. Se não houver chave disponível, cancele o seletor e veja se o Instagram oferece um método que você já configurou. Jamais aprove um número sem conferir se ele coincide com o da tentativa em curso.
3. Se entrar, continue no próprio site nessa janela. Para voltar em outro momento, use **Modo Safari → Abrir conversas**. Pode ser necessário entrar de novo. A janela principal continua com sua própria sessão. Para sair do Modo Safari, encerre a sessão no próprio Instagram. **Apagar sessão local** só limpa a janela principal.

### Filtro opcional no Modo Safari

Ative **Intervalo** em **Ajustes → Apps → Safari → Extensões** (no iOS 17, **Ajustes → Safari → Extensões**). Confira o estado no Modo Safari. Quando ativado, o [bloqueador](SafariBlocker/blockerList.json) também se aplica ao Instagram aberto no app Safari. Para desativá-lo, volte ao mesmo ajuste.

Esse filtro usa regras de URL e CSS. Ele bloqueia o carregamento direto da página `/reels/` e oculta atalhos e alguns cartões de Reels. Não injeta o script da janela principal, não transfere cookies e não acompanha a navegação. Ele preserva links para vídeos individuais recebidos no Direct. A rolagem de outros vídeos após abrir um link e as mudanças de página sem recarregamento podem passar pelo filtro. O visualizador de vídeo único descrito abaixo só existe na janela principal.

## Usar a janela principal

- A casa abre o início, onde ficam os Stories. Os balões voltam às conversas.
- Em **Mais opções** ficam a busca, a recarga e a ação de apagar a sessão local. Apagar a sessão descarta também o histórico dessa janela.
- Em uma conversa do Direct, toque na prévia de um Reel para abrir só o vídeo compartilhado. Use **Fechar** para voltar à conversa. O visualizador limita a navegação àquele vídeo. A aba Reels e as sugestões identificadas como Reels no feed continuam ocultas.
- O filtro mantém vídeos comuns e Stories. O visualizador depende de um link identificável na mensagem e do acesso da conta à publicação. Um vídeo sem rota ou marcação identificável pode escapar. Uma mudança no site também pode causar bloqueios indevidos. O app não oferece notificações push próprias.

## Implementação e privacidade

[`FocusCore`](Sources/FocusCore/NavigationPolicy.swift) verifica destinos de navegação. Somente os hosts HTTPS `www.instagram.com`, `instagram.com` e `m.instagram.com` podem abrir como página principal. Um link externo explícito pede confirmação. A política não é um firewall para as requisições do site.

[`BrowserModel`](App/BrowserModel.swift) mantém a sessão no armazenamento do WebKit e acompanha as mudanças no histórico. [`Filter.js`](App/Resources/Filter.js) roda no documento principal em um mundo de conteúdo isolado. Examina destinos de links, elementos de mídia e rótulos de controles sem ler o texto das conversas ou os campos de senha. A ponte envia apenas os eventos `blocked` e `attempt`. O site continua recebendo diretamente as informações enviadas a ele.

## Verificar

```sh
swift test
node --test Tests/Web/routes.test.cjs
xcodebuild -project Intervalo.xcodeproj -scheme Intervalo \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO build
```

O [roteiro de QA](docs/QA.md) cobre os testes do WebKit com páginas sintéticas e a validação manual em aparelho. A [integração contínua](.github/workflows/checks.yml) executa as suítes e compila o app para simulador. Nunca inclua credenciais ou conversas reais em testes, logs e relatórios de erro.

Projeto experimental sem vínculo com a Meta ou o Instagram.
