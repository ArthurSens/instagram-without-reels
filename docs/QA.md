# Validação do Intervalo

## Testes automáticos

Com Swift 5.9 ou superior e Node.js 22, execute na raiz do projeto.

```sh
swift test
node --test Tests/Web/routes.test.cjs
```

O primeiro comando verifica a política de navegação em Swift. O segundo executa o próprio `Filter.js` com uma ponte simulada. Para verificar também o DOM, o CSS e os eventos no WebKit, use o Playwright.

```sh
cd Tests/Web
npm install --ignore-scripts --no-package-lock
npx playwright install webkit
npm test
```

Em Linux, se faltarem bibliotecas do sistema, troque o comando de instalação do navegador por `npx playwright install --with-deps webkit`. O Playwright intercepta as requisições e monta páginas sintéticas locais. Nenhuma conta é necessária. O WebKit do Playwright e a ponte simulada não validam o isolamento de scripts do WKWebView, o login ou o HTML que a Meta envia para cada conta.

## Validação em iPhone

Use uma conta de teste. Registre a versão do iOS, o idioma e o commit. Repita com a menor versão de iOS suportada e a mais recente disponível.

- [ ] Após instalação limpa, confirme que o login é servido pelo Instagram. Conclua a autenticação e, se solicitado, o segundo fator. Feche e reabra o app. Verifique a sessão e o acesso às conversas.
- [ ] No Direct, digite uma mensagem e abra o teclado. Verifique se o campo e o botão de envio permanecem visíveis. Confira uma foto, um vídeo comum e um Reel compartilhado. A prévia do Reel deve continuar visível. Toque nela e confirme que o vídeo compartilhado abre em uma janela separada. Deslize para cima e confira se nenhum outro vídeo começa. Use **Fechar** e confira a posição na conversa e se o áudio parou. Repita com um link redirecionado. Verifique se a aba Reels e o feed de vídeos continuam bloqueados fora do Direct.
- [ ] Abra Início, veja um Story em vídeo, avance, volte e responda. Verifique um Story com link para Reel. O link deve permanecer indisponível sem ocultar o próprio Story.
- [ ] Role o feed e navegue por perfis e busca. Procure por cartões de Reels inseridos depois do carregamento inicial e por áudio em segundo plano. Fotos, carrosséis e publicações comuns devem continuar acessíveis.
- [ ] Repita as transições entre Direct, perfis e feed. Teste voltar, restaurar o app do segundo plano e recarregar. Confirme que nenhuma tela fica oculta depois de um bloqueio.
- [ ] Toque em um link externo, cancele a confirmação e confira se a conversa continua aberta. Na próxima tentativa, aceite e confira o destino no aplicativo escolhido pelo iOS. Confira se os links redirecionados pelo Instagram abrem uma foto dentro do app e um site externo apenas após confirmação.
- [ ] Desative a rede durante um carregamento, reative-a e tente novamente. Confira se a página volta sem duplicar os controles.
- [ ] Teste com VoiceOver, texto ampliado, modo escuro e teclado aberto. Confira os rótulos dos controles, o aviso de bloqueio e o foco após fechar alertas.
- [ ] Em Mais opções, cancele a exclusão da sessão local e confira se a conta continua aberta. Depois confirme a exclusão e reinicie o app. A tela de login deve reaparecer e o histórico anterior deve ficar inacessível.

Se passar um Reel, registre apenas a superfície afetada, a sequência de gestos e o formato do caminho, substituindo identificadores por exemplos fictícios. Remova parâmetros de consulta, nomes de conta, mensagens, cookies e dados de sessão dos relatos. Acrescente uma reprodução sintética à suíte antes de ajustar o filtro.

## Diagnóstico de login no iPhone

A compilação Debug tem **Mais opções → Diagnóstico de login**. Abrir o painel não inicia um login. A lista exibe até 12 transições em memória, por categoria fixa. A tela não mostra URLs, erros brutos nem conteúdo do site. O app descarta a lista ao encerrar o processo ou limpar a sessão. O WebKit continua com seu armazenamento normal de sessão. Não publique dados de conta nem capturas da verificação.

1. Consulte a lista após o problema ocorrer no fluxo normal. Uma janela cancelada ou uma navegação bloqueada é uma pista. A ausência de eventos não exclui uma falha no próprio documento, em uma requisição de rede ou na chave de acesso.
2. Para comparar, **Testar login sem filtro** abre a página de login oficial em outra WKWebView, dentro do mesmo armazenamento do app. Nenhum script ou ponte do Intervalo é injetado nessa janela. O teste permite uma janela secundária do próprio Instagram usando a configuração fornecida pelo WebKit e mantém o bloqueio de navegações para destinos externos. Não se trata de uma sessão do Safari.
3. Se a página oferecer uma alternativa já configurada, use-a diretamente no Instagram. Não aprove uma solicitação sem conferir a correspondência do número. Se o fluxo entrar em loop, interrompa e consulte **Eventos**. Não repita tentativas em sequência.
4. Só após confirmar o acesso pelo próprio site, toque em **Voltar ao Direct com esta sessão**. O botão apenas recarrega o Direct. Ele não comprova que houve autenticação.
5. Se necessário, compare com a navegação normal no Safari do mesmo aparelho. O Safari usa outra sessão. Se só o Safari funcionar, a limitação pode ser da WebView. Se só a janela de teste funcionar, a diferença pode ser a rota inicial, a ausência do script ou o suporte a janelas secundárias. Nenhum desses resultados, sozinho, prova uma causa.

A Apple exige associação do domínio para [chaves de acesso em WKWebView](https://developer.apple.com/documentation/authenticationservices/supporting-passkeys). A [associação](https://developer.apple.com/documentation/xcode/supporting-associated-domains) depende também do operador do domínio. O painel não altera esse requisito. O teste WebKit usa uma tela genérica local e não reproduz o serviço de autenticação da Meta.

## Modo Safari e chaves de acesso

No macOS, `swift test` também compila as regras com `WKContentRuleListStore`. A suíte do Playwright verifica exemplos de URL e aplica só os seletores das regras a páginas sintéticas. A validação final da extensão e do seletor de credenciais exige um iPhone.

1. Instale os dois alvos a partir do esquema **Intervalo**. Abra **Mais opções → Modo Safari** e confira o estado do filtro. Ative **Intervalo** em **Ajustes → Apps → Safari → Extensões** (iOS 17 sem a etapa **Apps**). Confirme que o estado se atualiza ao voltar. O status indica que o sistema habilitou a extensão, sem garantir o bloqueio em cada página.
2. Escolha **Abrir página de login**. Verifique se a barra do Safari exibe o site do Instagram. Se o serviço pedir uma chave de acesso, observe se aparece o seletor do iOS. Cancele se não tiver uma credencial válida. Não fotografe nem compartilhe QR, números, senhas ou telas de autenticação.
3. Registre separadamente se o seletor foi exibido, se o Instagram ofereceu outro método, se a verificação foi aceita e se o Direct abriu autenticado. O seletor ou o QR por si só não confirma login. Não repita um fluxo em loop nem aprove solicitações sem correspondência.
4. Se entrou, visite o Direct na mesma janela e confira um Story, uma publicação e uma conversa. Feche a janela e verifique **Abrir conversas**. Registre se a sessão persistiu. A janela principal não deve importar essa sessão. Confirme que **Apagar sessão local** deixa claro seu alcance.
5. Com a extensão ativa, compare a aba de Reels e o carregamento de `/reels/` no Modo Safari e no app Safari. Verifique se um link para Reel individual em uma conversa continua disponível. Confira separadamente as transições internas sem recarga e o avanço após abrir um vídeo individual. Essas situações têm cobertura limitada. Desative o filtro no mesmo ajuste se desejar restaurar o comportamento anterior.
