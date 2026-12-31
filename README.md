# Intervalo

Cliente independente para iPhone que abre o Instagram Web no Direct e filtra os Reels no aparelho. A barra do app usa SwiftUI. Conversas, Stories, perfis e publicações são exibidos pelo próprio site do Instagram em uma `WKWebView`.

## Rodar no iPhone

Em um Mac com Xcode 15 ou superior, abra o projeto e escolha o esquema **Intervalo**. Use uma versão do Xcode compatível com o iOS do seu aparelho. O alvo mínimo é iOS 17.

```sh
git clone https://github.com/ArthurSens/instagram-without-reels.git
cd instagram-without-reels
open Intervalo.xcodeproj
```

1. Para testar no simulador, selecione um iPhone no Xcode e pressione **⌘R**.
2. Para instalar no aparelho, selecione o alvo **Intervalo → Signing & Capabilities**. Escolha seu **Team** e troque `dev.intervalo.social` por um identificador exclusivo. Se o iPhone solicitar, habilite o Modo de Desenvolvedor.
3. Selecione o iPhone como destino e pressione **⌘R**. Entre pelo formulário do Instagram. O login via Facebook pode exigir navegação entre domínios que o app bloqueia.

O projeto usa um pacote Swift local. Não há servidor ou chave de API para configurar. O app não modifica a instalação oficial do Instagram. Links abertos em outros aplicativos ficam fora do filtro.

## Usar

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
