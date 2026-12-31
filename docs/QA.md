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
