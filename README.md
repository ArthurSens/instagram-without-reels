# Intervalo

App independente para iPhone que abre o Instagram no Safari dentro do app. O foco é acessar o Direct, a busca, o feed e os Stories sem o atalho para a rolagem de Reels. O bloqueador é uma extensão do Safari incluída no app. Ele também afeta o Instagram no Safari do iPhone quando está ativo.

## Atualizar uma instalação existente

Instale por cima da versão anterior, mantendo o mesmo **Team** e identificador de pacote. Não apague o app antes de atualizar. A sessão é administrada pelo Safari e a permanência do login depende do iOS e do Instagram.

## Instalar pelo Xcode

Use um Mac com uma versão do Xcode compatível com o iPhone. O app exige iOS 17 ou posterior.

```sh
git clone https://github.com/ArthurSens/instagram-without-reels.git
cd instagram-without-reels
open Intervalo.xcodeproj
```

1. No **projeto Intervalo → Build Settings → All**, ajuste `INTERVALO_BUNDLE_ID` para o seu identificador. O alvo SafariBlocker usa o mesmo identificador com o sufixo `.Reels`.
2. Em **Signing & Capabilities**, selecione o mesmo **Team** para os alvos Intervalo e SafariBlocker.
3. Escolha o esquema **Intervalo**, selecione o iPhone e pressione **⌘R**. Siga as instruções do iOS caso ele solicite o Modo de Desenvolvedor.
4. Ative **Intervalo** em **Ajustes → Apps → Safari → Extensões**. No iOS 17, use **Ajustes → Safari → Extensões**. Se usa perfis do Safari, confira o perfil ativo. Permita o bloqueio de conteúdo para o Instagram.
5. Abra o Intervalo. O Direct abre assim que o iOS confirmar a extensão ativa e a atualização das regras terminar. Se a verificação falhar, use **Verificar novamente**. A partir do iOS 26.2, em builds com o SDK correspondente, **Abrir ajustes da extensão** leva aos ajustes do bloqueador. A ativação é feita pelo usuário.

## Uso

- Para acessar os atalhos **Conversas**, **Feed e Stories** e **Entrar**, feche a janela do Safari pelo controle superior esquerdo. Para sair da conta, use o próprio Instagram.
- O Safari pode exibir uma faixa com o ícone do Instagram e o botão **Abrir**. Use o **×** ao lado de **Abrir** para dispensar a faixa. O iOS controla essa interface. Os seletores da extensão ocultam apenas convites identificáveis no HTML do site.
- As regras procuram a aba de Reels por destino, rótulo, ícone e contexto de navegação. Elas bloqueiam a carga direta de `/reels/`, `/explore/reels/` e páginas de áudio de Reels com ID numérico. Também procuram atalhos em abas de perfis, no feed e em grades do Explorar.
- A extensão preserva links de vídeos individuais no Direct. Depois de abrir um vídeo, pode ser possível avançar para outro. A consulta ao iOS confirma o estado da extensão, sem inspecionar a página. Mudanças de interface, exceções de bloqueio por site e navegação sem recarga podem deixar passar Reels.
- Para conferir uma atualização, volte aos atalhos e leia a versão e o número da compilação. Se o filtro não estiver disponível, a tela de ativação mostra a mesma informação. O app verifica antes de apresentar o Safari e ao voltar ao primeiro plano. Ele não encerra uma conversa aberta se os ajustes mudarem.
- A lista de notificações é parte do site. O Intervalo não registra o aparelho para push nem implementa alertas próprios.

## Arquitetura e privacidade

O app apresenta [SFSafariViewController](https://developer.apple.com/documentation/safariservices/sfsafariviewcontroller) em tela cheia, sem sobreposições. O [pacote local](Sources/FocusCore/SafariLaunch.swift) define três destinos fixos e limita a abertura automática a uma vez por janela. O Intervalo não injeta JavaScript, não lê formulários ou conversas e não copia cookies. A extensão entrega [regras declarativas](SafariBlocker/blockerList.json) ao Safari. Não há servidor, telemetria ou API privada.

Veja o [roteiro de validação](docs/QA.md) para executar os testes e verificar o comportamento no aparelho. Projeto experimental sem vínculo com a Meta.
