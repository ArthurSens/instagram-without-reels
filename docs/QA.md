# Verificação do Intervalo

## Testes automáticos

```sh
swift test
cd Tests/Web
npm install --ignore-scripts --no-package-lock
npx playwright install webkit
npm test
```

No macOS, o Swift também compila o JSON da extensão com o WebKit da Apple. No Linux, o Playwright pode precisar de `npx playwright install --with-deps webkit`. Os testes de página usam HTML sintético offline e aplicam os seletores CSS. Eles não reproduzem o serviço de autenticação nem a barra nativa do Safari.

O [workflow do GitHub](../.github/workflows/checks.yml) confere o pacote da extensão e abre o app duas vezes sem reinstalar no simulador. Essas aberturas verificam se o processo continua vivo. A permanência de uma sessão autenticada só pode ser confirmada com uma conta.

## Validação no iPhone

Use uma conta de teste. Não publique conversas, identificadores, URLs com parâmetros, senhas, cookies, códigos ou imagens da autenticação.

- [ ] Instale sobre a versão anterior com o mesmo identificador e equipe. Confira se a sessão foi preservada na atualização. Caso o Instagram exija login, use o formulário oficial e confirme a verificação no aparelho.
- [ ] No Intervalo, verifique a versão e o número da compilação abaixo dos atalhos ou das instruções. A compilação deste teste é **0.2.1 (3)**.
- [ ] Com a extensão desativada, inicie o app. Confirme que não há atalho que abra uma nova janela sem filtro. Confira a instrução de ativação e, quando disponível, o botão **Abrir ajustes da extensão**. Ative a extensão e volte. Confirme que o Direct abre uma vez. Se a verificação falhar, confira a permissão de bloqueio para o site e use **Verificar novamente**.
- [ ] Na barra inferior, confira Início, Buscar, Direct e Perfil. O atalho de Reels deve estar oculto. Teste a área entre Buscar e Direct para detectar um botão invisível ainda clicável. Troque de página, volte e repita.
- [ ] Vá do Direct ao feed, ao Explorar e a um perfil. Confira se há atalhos de Reels em abas ou miniaturas. Teste a busca e os posts comuns no mesmo fluxo. Anote a superfície de qualquer atalho restante, sem registrar conteúdo pessoal.
- [ ] Confira uma pesquisa, uma foto, um Story, a lista de notificações e uma conversa. Verifique se o campo de mensagem funciona e um Reel recebido continua acessível. Não envie mensagens sem autorização.
- [ ] Se a faixa nativa do Instagram aparecer, toque no × ao lado de Abrir. Registre se volta após fechar e abrir o site. O controle superior esquerdo fecha a janela e deve usar o estilo Concluído. O ícone varia com a versão do iOS.
- [ ] Com uma conversa aberta, coloque o app em segundo plano e volte. Confirme que a conversa permanece aberta. Feche a janela do Safari, confira os atalhos e abra Conversas novamente. Registre se exigiu login.
- [ ] Encerre o processo do Intervalo e abra novamente sem reinstalar. Registre separadamente se o Direct voltou autenticado. Não confunda esse teste com a retomada em segundo plano.
- [ ] Se aparecer um alerta na tela bloqueada, confira qual app o enviou. A lista do site e os alertas do app oficial não comprovam push do Intervalo.
- [ ] Verifique os atalhos com texto ampliado, VoiceOver e modo escuro.

O [Smart App Banner](https://developer.apple.com/documentation/webkit/promoting-apps-with-smart-app-banners) é parte do Safari e não aparece no simulador. Um teste de CSS não valida sua remoção.
