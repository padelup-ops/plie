/** Brazilian Portuguese. Follows en.js sentence for sentence. */
export default {
  /** The language's own name, shown in the list of languages at the foot of the page. */
  name: "Português",
  nav: { legal: "Regras e privacidade", support: "Ajuda e contato" },
  /** Stands in for the contact address when the server has none configured. */
  contactFallback: "o endereço indicado na página do app na App Store",
  legalTitle: "regras e privacidade",
  supportTitle: "ajuda e contato",
  legal: ({ contact, days, letters }) => `<h1>Regras e privacidade</h1>
<p class="updated">Última atualização: dezembro de 2026</p>

<h2>Regras de uso</h2>
<ul>
  <li>O Somewho é para pessoas com 18 anos ou mais.</li>
  <li>Antes de cada conversa você vê o cartão da outra pessoa (apelido, país, interesses) e aceita ou passa. A conversa só começa se todos aceitarem.</li>
  <li>Não há tolerância para assédio, ameaças, discurso de ódio, conteúdo sexual não solicitado, spam ou golpes.</li>
  <li>Qualquer conteúdo que sexualize menores leva a um banimento e pode ser denunciado às autoridades.</li>
  <li>Não compartilhe informações pessoais (nome completo, endereço, dados bancários, senhas), suas ou de outras pessoas.</li>
  <li>Você pode denunciar qualquer pessoa com quem esteja conversando, a qualquer momento, pela conversa. Você sai da conversa e não é mais colocado em contato com essa pessoa. As denúncias são analisadas em até 24 horas; várias denúncias levam a um banimento temporário, e as violações graves, à exclusão do serviço.</li>
  <li><strong>Bloquear</strong>. Só bloquear: você nunca mais será conectado a essa pessoa e as mensagens dela somem da sua tela. Nada é enviado à moderação.</li>
  <li>Ao usar o Somewho, você aceita estas regras. Podemos suspender o acesso de qualquer pessoa que as descumpra.</li>
</ul>

<h2>O que tratamos</h2>
<ul>
  <li><strong>Mensagens</strong>: retransmitidas pelo servidor às outras pessoas da conversa, sem serem armazenadas. As últimas 40 mensagens de uma conversa ficam guardadas na memória enquanto ela durar, para que um app que volta possa se atualizar. Elas só são gravadas em disco se alguém da conversa a denunciar, para que a denúncia possa ser analisada.</li>
  <li><strong>Mensagens de voz</strong>: opcionais, e trocadas apenas entre pessoas que as ativaram, as duas. Uma mensagem de voz dura no máximo 30 segundos. O servidor a mantém na memória enquanto a conversa dura, para que possa ser ouvida, e depois a apaga. Ela só é gravada em disco se alguém da conversa a denunciar, para que a denúncia possa ser analisada, e é excluída com a denúncia. O app só usa o microfone enquanto você grava.</li>
  <li><strong>Denúncias</strong>: o motivo, as últimas mensagens da conversa, o país da pessoa denunciada e identificadores embaralhados das duas pessoas. Guardadas por ${days} dias e depois excluídas.</li>
  <li><strong>Cartão</strong>: o apelido e os interesses que você escolhe. Com o seu país, são mostrados às pessoas a quem você é proposto e com quem conversa. Ficam no seu aparelho; o servidor só os mantém em memória enquanto você está conectado. O apelido de uma pessoa denunciada é guardado com a denúncia.</li>
  <li><strong>País</strong>: deduzido do seu endereço IP e mostrado às pessoas com quem você conversa. O endereço IP em si nunca é mostrado, e só é guardado de forma embaralhada, na memória, para aplicar banimentos.</li>
  <li><strong>Identificador do dispositivo</strong>: um identificador aleatório criado quando o app é instalado, guardado de forma embaralhada, usado apenas para aplicar bloqueios e banimentos. Não é um identificador de publicidade e não está vinculado ao seu nome nem a nenhuma conta.</li>
  <li><strong>Notificações</strong>: se você as permitir, o endereço que a Apple atribui ao seu dispositivo para as notificações fica guardado na memória durante a sua sessão. Quando você sai do app durante uma conversa, seu lugar é mantido por alguns minutos e as mensagens que você recebe são enviadas a você como notificações pelo serviço da Apple, com o texto incluído.</li>
  <li>Sem conta, sem nome, sem lista de contatos, sem histórico de conversas, sem publicidade, sem rastreadores, sem ferramentas de análise.</li>
</ul>

<h2>Quem recebe</h2>
<ul>
  <li>As pessoas da sua conversa recebem suas mensagens e veem seu país.</li>
  <li>A Apple entrega as notificações.</li>
  <li>Nosso provedor de hospedagem opera o servidor; ele pode estar localizado fora do seu país.</li>
  <li>Não vendemos nada e não compartilhamos nada com anunciantes. Podemos repassar informações às autoridades quando a lei exigir.</li>
</ul>

${letters}

<h2>Somewho Plus</h2>
<p>O Somewho Plus é um conjunto de opções pagas vendidas no app para iPhone: uma assinatura mensal renovada automaticamente, ou um passe de 24 horas pago uma única vez. O preço é mostrado no app antes da compra. Todo o resto do app continua gratuito.</p>
<p>O pagamento é feito pela sua conta Apple; nunca vemos seus dados de pagamento. A assinatura é renovada pelo mesmo preço até que você a cancele, pelo menos 24 horas antes do fim do período, nos ajustes da sua conta Apple. Um passe não é renovado. Os reembolsos são solicitados à Apple.</p>
<p>Para ativar as opções, o app envia ao nosso servidor o comprovante de compra emitido pela Apple (um recibo assinado que indica o produto e suas datas, sem seu nome nem seus dados de pagamento). O servidor o verifica e não o guarda.</p>
<p>As compras são regidas pelo contrato de licença padrão da Apple: <a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/">Termos de Uso (EULA)</a>. As regras de uso se aplicam da mesma forma com ou sem as opções.</p>
<h2>Seus direitos</h2>
<p>Você pode perguntar o que guardamos sobre o seu dispositivo, e pedir que seja excluído, escrevendo para ${contact}. Como não há conta, informe a data e a hora aproximada da conversa em questão. Excluir o app remove o identificador do seu dispositivo.</p>

<h2>Contato</h2>
<p>Perguntas, denúncias ou solicitações sobre seus dados: ${contact}.</p>`,
  support: ({ contact, legalHref, letters }) => `<h1>Ajuda e contato</h1>
<h2>Fale conosco</h2>
<p>Escreva para ${contact}. Respondemos às denúncias de abuso em até 24 horas.</p>

<h2>Alguém está se comportando mal</h2>
<p>Na conversa, toque em <strong>Denunciar</strong> no canto superior direito, escolha um motivo (e, em um grupo, a pessoa) e depois confirme. Você sai da conversa na hora e não é mais colocado em contato com essa pessoa. As últimas mensagens são enviadas à moderação.</p>

<h2>Saí do app: minha conversa foi perdida?</h2>
<p>Não. Seu lugar é mantido por 10 minutos. No iPhone, com as notificações permitidas, cada mensagem chega a você como notificação; abra o app de novo e a conversa está lá, com o que você perdeu.</p>

<h2>Não estou recebendo notificações</h2>
<p>Verifique se as notificações estão permitidas para o Somewho nos Ajustes do seu iPhone. Elas só são enviadas enquanto uma conversa está em andamento, ou enquanto você espera por uma.</p>

<h2>Meu acesso está suspenso</h2>
<p>Várias pessoas diferentes denunciaram você em pouco tempo. A suspensão termina sozinha no horário mostrado no app. Se você acha que é um engano, escreva para nós.</p>

<h2>O que vocês guardam sobre mim?</h2>
<p>Sem conta, sem nome, sem histórico. Os detalhes estão na página de <a href="${legalHref}">regras e privacidade</a>.</p>

${letters}`,
};
