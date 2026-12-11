/**
 * What the legal and help pages say about letters, in the languages of the app.
 * Letters are stored, unlike chat messages: this is where the pages say so. Keep it in step with src/letters.
 * The names in quotes are the labels of the app (app/src/locales, under `letters`).
 */
export default {
  fr: {
    legal: ({ days, reportDays }) => `<h2>Lettres</h2>
<p>Les lettres fonctionnent autrement que les discussions : elles sont enregistrées sur notre serveur, le temps d’être remises, lues et de recevoir une réponse.</p>
<ul>
  <li><strong>Ce qui est gardé</strong> : le texte de vos lettres et de vos réponses, leur date, votre pays, la langue de votre application et l’identifiant brouillé de votre appareil. Si vous autorisez les notifications, l’adresse que donne Apple à votre appareil est gardée pour vous prévenir qu’une lettre ou une réponse est arrivée.</li>
  <li><strong>Qui les lit</strong> : chaque lettre est remise à une seule personne, qui voit son texte et votre pays, rien d’autre. Elle peut y répondre une fois.</li>
  <li><strong>Partage</strong> : vous pouvez partager vos propres lettres hors de l’application. La personne qui reçoit votre lettre ne se voit proposer de la partager, en image avec votre pays, que si vous avez coché « Elle peut être partagée » en l’écrivant.</li>
  <li><strong>Durée</strong> : les lettres et leurs réponses sont supprimées ${days} jours après leur écriture. Une lettre signalée est transmise à la modération et conservée ${reportDays} jours avec le signalement.</li>
  <li><strong>Tout effacer</strong> : dans « Lettres », le menu propose « Effacer mes lettres ». Tout ce que vous avez écrit est supprimé aussitôt, y compris chez les personnes qui l’ont reçu.</li>
  <li>Les liens, les coordonnées et les noms de réseaux sociaux sont refusés dans les lettres.</li>
</ul>`,
    support: ({ days }) => `<h2>Comment marchent les lettres ?</h2>
<p>Écrivez une lettre : elle est remise à une seule personne, quelque part dans le monde, et vous recevez en échange la prochaine lettre écrite par quelqu’un d’autre. Chaque lettre peut recevoir une seule réponse. Les lettres sont gardées ${days} jours ; « Effacer mes lettres », dans le menu de « Lettres », supprime tout de suite ce que vous avez écrit.</p>`,
  },
  en: {
    legal: ({ days, reportDays }) => `<h2>Letters</h2>
<p>Letters work differently from chats: they are stored on our server for as long as it takes to deliver them, have them read and answered.</p>
<ul>
  <li><strong>What is kept</strong>: the text of your letters and replies, their date, your country, the language of your app and the scrambled identifier of your device. If you allow notifications, the address Apple gives your device is kept so that you can be told when a letter or a reply arrives.</li>
  <li><strong>Who reads them</strong>: each letter is delivered to one person only, who sees its text and your country, nothing else. That person may reply once.</li>
  <li><strong>Sharing</strong>: you can share your own letters outside the app. The person who receives your letter is offered to share it, as an image with your country, only if you ticked “It may be shared” when writing it.</li>
  <li><strong>How long</strong>: letters and their replies are deleted ${days} days after they were written. A reported letter is passed to moderation and kept ${reportDays} days with the report.</li>
  <li><strong>Erasing everything</strong>: in “Letters”, the menu offers “Erase my letters”. Everything you wrote is deleted at once, including from the mailboxes of the people who received it.</li>
  <li>Links, contact details and names of social networks are refused in letters.</li>
</ul>`,
    support: ({ days }) => `<h2>How do letters work?</h2>
<p>Write a letter: it is delivered to one person only, somewhere in the world, and in return you receive the next letter written by someone else. Each letter can get a single reply. Letters are kept ${days} days; “Erase my letters”, in the menu of “Letters”, deletes what you wrote right away.</p>`,
  },
  es: {
    legal: ({ days, reportDays }) => `<h2>Cartas</h2>
<p>Las cartas funcionan de otra manera que los chats: se guardan en nuestro servidor el tiempo necesario para entregarlas, leerlas y responderlas.</p>
<ul>
  <li><strong>Qué se guarda</strong>: el texto de tus cartas y respuestas, su fecha, tu país, el idioma de tu app y el identificador ofuscado de tu dispositivo. Si permites las notificaciones, la dirección que Apple asigna a tu dispositivo se guarda para avisarte de que ha llegado una carta o una respuesta.</li>
  <li><strong>Quién las lee</strong>: cada carta se entrega a una sola persona, que ve su texto y tu país, nada más. Puede responder una vez.</li>
  <li><strong>Compartir</strong>: puedes compartir tus propias cartas fuera de la app. A la persona que recibe tu carta solo se le ofrece compartirla, como imagen con tu país, si marcaste «Se puede compartir» al escribirla.</li>
  <li><strong>Duración</strong>: las cartas y sus respuestas se eliminan ${days} días después de escribirse. Una carta reportada se transmite a la moderación y se conserva ${reportDays} días con el reporte.</li>
  <li><strong>Borrarlo todo</strong>: en «Cartas», el menú ofrece «Borrar mis cartas». Todo lo que escribiste se elimina de inmediato, también en los buzones de quienes lo recibieron.</li>
  <li>En las cartas se rechazan los enlaces, los datos de contacto y los nombres de redes sociales.</li>
</ul>`,
    support: ({ days }) => `<h2>¿Cómo funcionan las cartas?</h2>
<p>Escribe una carta: se entrega a una sola persona, en algún lugar del mundo, y a cambio recibes la siguiente carta que escriba otra persona. Cada carta puede recibir una sola respuesta. Las cartas se guardan ${days} días; «Borrar mis cartas», en el menú de «Cartas», elimina enseguida lo que escribiste.</p>`,
  },
  pt: {
    legal: ({ days, reportDays }) => `<h2>Cartas</h2>
<p>As cartas funcionam de outro jeito que as conversas: ficam guardadas no nosso servidor pelo tempo necessário para serem entregues, lidas e respondidas.</p>
<ul>
  <li><strong>O que é guardado</strong>: o texto das suas cartas e respostas, a data delas, o seu país, o idioma do seu app e o identificador embaralhado do seu dispositivo. Se você permitir as notificações, o endereço que a Apple dá ao seu dispositivo é guardado para avisar você quando uma carta ou uma resposta chegar.</li>
  <li><strong>Quem lê</strong>: cada carta é entregue a uma única pessoa, que vê o texto e o seu país, nada mais. Ela pode responder uma vez.</li>
  <li><strong>Compartilhamento</strong>: você pode compartilhar as suas próprias cartas fora do app. A pessoa que recebe a sua carta só tem a opção de compartilhá-la, como imagem com o seu país, se você marcou “Pode ser compartilhada” ao escrevê-la.</li>
  <li><strong>Duração</strong>: as cartas e as respostas são excluídas ${days} dias depois de escritas. Uma carta denunciada é encaminhada à moderação e guardada por ${reportDays} dias com a denúncia.</li>
  <li><strong>Apagar tudo</strong>: em “Cartas”, o menu oferece “Apagar minhas cartas”. Tudo o que você escreveu é excluído na hora, inclusive nas caixas das pessoas que receberam.</li>
  <li>Links, dados de contato e nomes de redes sociais são recusados nas cartas.</li>
</ul>`,
    support: ({ days }) => `<h2>Como funcionam as cartas?</h2>
<p>Escreva uma carta: ela é entregue a uma única pessoa, em algum lugar do mundo, e em troca você recebe a próxima carta escrita por outra pessoa. Cada carta pode receber uma única resposta. As cartas ficam guardadas por ${days} dias; “Apagar minhas cartas”, no menu de “Cartas”, exclui na hora o que você escreveu.</p>`,
  },
  de: {
    legal: ({ days, reportDays }) => `<h2>Briefe</h2>
<p>Briefe funktionieren anders als Chats: Sie werden auf unserem Server gespeichert, solange es dauert, sie zuzustellen, zu lesen und zu beantworten.</p>
<ul>
  <li><strong>Was gespeichert wird</strong>: der Text deiner Briefe und Antworten, ihr Datum, dein Land, die Sprache deiner App und die verschleierte Kennung deines Geräts. Wenn du Mitteilungen erlaubst, wird die Adresse gespeichert, die Apple deinem Gerät gibt, um dich zu benachrichtigen, wenn ein Brief oder eine Antwort ankommt.</li>
  <li><strong>Wer sie liest</strong>: Jeder Brief wird einer einzigen Person zugestellt, die seinen Text und dein Land sieht, sonst nichts. Sie kann einmal antworten.</li>
  <li><strong>Teilen</strong>: Deine eigenen Briefe kannst du außerhalb der App teilen. Der Person, die deinen Brief bekommt, wird das Teilen – als Bild mit deinem Land – nur angeboten, wenn du beim Schreiben „Darf geteilt werden“ angekreuzt hast.</li>
  <li><strong>Dauer</strong>: Briefe und ihre Antworten werden ${days} Tage nach dem Schreiben gelöscht. Ein gemeldeter Brief wird an die Moderation weitergegeben und ${reportDays} Tage mit der Meldung aufbewahrt.</li>
  <li><strong>Alles löschen</strong>: Unter „Briefe“ bietet das Menü „Meine Briefe löschen“ an. Alles, was du geschrieben hast, wird sofort gelöscht, auch bei den Personen, die es bekommen haben.</li>
  <li>Links, Kontaktdaten und Namen sozialer Netzwerke werden in Briefen abgelehnt.</li>
</ul>`,
    support: ({ days }) => `<h2>Wie funktionieren die Briefe?</h2>
<p>Schreib einen Brief: Er wird einer einzigen Person irgendwo auf der Welt zugestellt, und dafür bekommst du den nächsten Brief, den jemand anderes schreibt. Jeder Brief kann eine einzige Antwort bekommen. Briefe werden ${days} Tage aufbewahrt; „Meine Briefe löschen“ im Menü von „Briefe“ löscht sofort, was du geschrieben hast.</p>`,
  },
  it: {
    legal: ({ days, reportDays }) => `<h2>Lettere</h2>
<p>Le lettere funzionano diversamente dalle chat: vengono salvate sul nostro server per il tempo necessario a consegnarle, leggerle e rispondere.</p>
<ul>
  <li><strong>Che cosa viene conservato</strong>: il testo delle tue lettere e delle tue risposte, la loro data, il tuo paese, la lingua della tua app e l’identificativo offuscato del tuo dispositivo. Se autorizzi le notifiche, l’indirizzo che Apple assegna al tuo dispositivo viene conservato per avvisarti quando arriva una lettera o una risposta.</li>
  <li><strong>Chi le legge</strong>: ogni lettera viene consegnata a una sola persona, che vede il testo e il tuo paese, nient’altro. Può rispondere una volta.</li>
  <li><strong>Condivisione</strong>: puoi condividere le tue lettere fuori dall’app. Alla persona che riceve la tua lettera viene proposto di condividerla, come immagine con il tuo paese, solo se hai spuntato «Può essere condivisa» scrivendola.</li>
  <li><strong>Durata</strong>: le lettere e le risposte vengono eliminate ${days} giorni dopo essere state scritte. Una lettera segnalata viene trasmessa alla moderazione e conservata per ${reportDays} giorni con la segnalazione.</li>
  <li><strong>Cancellare tutto</strong>: in «Lettere», il menu propone «Cancella le mie lettere». Tutto ciò che hai scritto viene eliminato subito, anche presso le persone che l’hanno ricevuto.</li>
  <li>Link, recapiti e nomi di social network vengono rifiutati nelle lettere.</li>
</ul>`,
    support: ({ days }) => `<h2>Come funzionano le lettere?</h2>
<p>Scrivi una lettera: viene consegnata a una sola persona, da qualche parte nel mondo, e in cambio ricevi la prossima lettera scritta da qualcun altro. Ogni lettera può ricevere una sola risposta. Le lettere vengono conservate per ${days} giorni; «Cancella le mie lettere», nel menu di «Lettere», elimina subito ciò che hai scritto.</p>`,
  },
  ru: {
    legal: ({ days, reportDays }) => `<h2>Письма</h2>
<p>Письма устроены иначе, чем чаты: они хранятся на нашем сервере столько, сколько нужно, чтобы их доставить, прочитать и ответить на них.</p>
<ul>
  <li><strong>Что хранится</strong>: текст ваших писем и ответов, их дата, ваша страна, язык вашего приложения и закодированный идентификатор вашего устройства. Если вы разрешили уведомления, хранится адрес, который Apple выдаёт вашему устройству, чтобы сообщить вам о новом письме или ответе.</li>
  <li><strong>Кто их читает</strong>: каждое письмо доставляется только одному человеку, который видит его текст и вашу страну, и больше ничего. Он может ответить один раз.</li>
  <li><strong>Публикация</strong>: своими письмами вы можете делиться за пределами приложения. Получателю вашего письма предлагается поделиться им (в виде картинки с вашей страной), только если при написании вы отметили «Письмом можно делиться».</li>
  <li><strong>Срок</strong>: письма и ответы удаляются через ${days} дн. после написания. Письмо, на которое пожаловались, передаётся модерации и хранится ${reportDays} дн. вместе с жалобой.</li>
  <li><strong>Удалить всё</strong>: в разделе «Письма» в меню есть пункт «Стереть мои письма». Всё, что вы написали, удаляется сразу, в том числе у тех, кто это получил.</li>
  <li>Ссылки, контактные данные и названия соцсетей в письмах не принимаются.</li>
</ul>`,
    support: ({ days }) => `<h2>Как работают письма?</h2>
<p>Напишите письмо: оно будет доставлено только одному человеку где-то в мире, а взамен вы получите следующее письмо, написанное кем-то другим. На каждое письмо можно ответить один раз. Письма хранятся ${days} дн.; пункт «Стереть мои письма» в меню раздела «Письма» сразу удаляет всё, что вы написали.</p>`,
  },
  ar: {
    legal: ({ days, reportDays }) => `<h2>الرسائل البريدية</h2>
<p>تعمل الرسائل البريدية بطريقة مختلفة عن المحادثات: تُحفظ على خادمنا المدة اللازمة لتسليمها وقراءتها والرد عليها.</p>
<ul>
  <li><strong>ما الذي يُحفظ</strong>: نص رسائلك وردودك، وتاريخها، وبلدك، ولغة تطبيقك، والمعرّف المموّه لجهازك. إذا سمحت بالإشعارات، يُحفظ العنوان الذي تمنحه Apple لجهازك لإعلامك بوصول رسالة أو رد.</li>
  <li><strong>من يقرؤها</strong>: تُسلَّم كل رسالة إلى شخص واحد فقط، يرى نصها وبلدك ولا شيء غير ذلك. ويمكنه الرد مرة واحدة.</li>
  <li><strong>المشاركة</strong>: يمكنك مشاركة رسائلك أنت خارج التطبيق. أما من يستلم رسالتك فلا تُعرض عليه مشاركتها، كصورة مع بلدك، إلا إذا حددت «يمكن مشاركتها» عند كتابتها.</li>
  <li><strong>المدة</strong>: تُحذف الرسائل وردودها بعد ${days} يومًا من كتابتها. الرسالة المبلَّغ عنها تُحال إلى الإشراف وتُحفظ ${reportDays} يومًا مع البلاغ.</li>
  <li><strong>محو كل شيء</strong>: في «الرسائل»، تعرض القائمة «محو رسائلي». يُحذف فورًا كل ما كتبته، حتى لدى من استلموه.</li>
  <li>تُرفض في الرسائل الروابط وبيانات الاتصال وأسماء شبكات التواصل.</li>
</ul>`,
    support: ({ days }) => `<h2>كيف تعمل الرسائل البريدية؟</h2>
<p>اكتب رسالة: تُسلَّم إلى شخص واحد فقط في مكان ما من العالم، وفي المقابل تصلك الرسالة التالية التي يكتبها شخص آخر. يمكن أن تتلقى كل رسالة ردًا واحدًا. تُحفظ الرسائل ${days} يومًا؛ و«محو رسائلي» في قائمة «الرسائل» يحذف فورًا ما كتبته.</p>`,
  },
  hi: {
    legal: ({ days, reportDays }) => `<h2>चिट्ठियाँ</h2>
<p>चिट्ठियाँ चैट से अलग तरह से काम करती हैं: उन्हें पहुँचाने, पढ़े जाने और जवाब मिलने तक वे हमारे सर्वर पर रखी जाती हैं।</p>
<ul>
  <li><strong>क्या रखा जाता है</strong>: आपकी चिट्ठियों और जवाबों का पाठ, उनकी तारीख़, आपका देश, आपके ऐप की भाषा और आपके डिवाइस का स्क्रैम्बल किया गया पहचानकर्ता। अगर आप सूचनाओं की अनुमति देते हैं, तो Apple आपके डिवाइस को जो पता देता है वह रखा जाता है, ताकि चिट्ठी या जवाब आने पर आपको बताया जा सके।</li>
  <li><strong>कौन पढ़ता है</strong>: हर चिट्ठी सिर्फ़ एक व्यक्ति को पहुँचाई जाती है, जो उसका पाठ और आपका देश देखता है, और कुछ नहीं। वह एक बार जवाब दे सकता है।</li>
  <li><strong>साझा करना</strong>: आप अपनी चिट्ठियाँ ऐप के बाहर साझा कर सकते हैं। आपकी चिट्ठी पाने वाले व्यक्ति को उसे साझा करने का विकल्प (आपके देश के साथ तस्वीर के रूप में) तभी मिलता है जब आपने लिखते समय “इसे साझा किया जा सकता है” चुना हो।</li>
  <li><strong>अवधि</strong>: चिट्ठियाँ और उनके जवाब लिखे जाने के ${days} दिन बाद हटा दिए जाते हैं। रिपोर्ट की गई चिट्ठी मॉडरेशन को भेजी जाती है और रिपोर्ट के साथ ${reportDays} दिन रखी जाती है।</li>
  <li><strong>सब कुछ मिटाना</strong>: “चिट्ठियाँ” के मेनू में “मेरी चिट्ठियाँ मिटाएँ” का विकल्प है। आपने जो कुछ लिखा है वह तुरंत हटा दिया जाता है, उन लोगों के पास से भी जिन्हें वह मिला था।</li>
  <li>चिट्ठियों में लिंक, संपर्क जानकारी और सोशल नेटवर्क के नाम स्वीकार नहीं किए जाते।</li>
</ul>`,
    support: ({ days }) => `<h2>चिट्ठियाँ कैसे काम करती हैं?</h2>
<p>एक चिट्ठी लिखें: वह दुनिया में कहीं सिर्फ़ एक व्यक्ति को पहुँचाई जाती है, और बदले में आपको किसी और की लिखी अगली चिट्ठी मिलती है। हर चिट्ठी को एक ही जवाब मिल सकता है। चिट्ठियाँ ${days} दिन रखी जाती हैं; “चिट्ठियाँ” के मेनू में “मेरी चिट्ठियाँ मिटाएँ” आपका लिखा सब कुछ तुरंत हटा देता है।</p>`,
  },
  zh: {
    legal: ({ days, reportDays }) => `<h2>信件</h2>
<p>信件与聊天的运作方式不同：信件会保存在我们的服务器上，直到完成投递、阅读和回复。</p>
<ul>
  <li><strong>保存的内容</strong>：您的信件和回信的文字、日期、您所在的国家、您应用的语言，以及您设备经过打乱处理的标识符。如果您允许通知，Apple 分配给您设备的地址会被保存，以便在信件或回信到达时通知您。</li>
  <li><strong>谁会读到</strong>：每封信只投递给一个人，对方只能看到信的内容和您所在的国家，别无其他。对方可以回信一次。</li>
  <li><strong>分享</strong>：您可以在应用之外分享自己写的信。只有当您在写信时勾选了“允许分享”，收信人才会看到分享选项（以图片形式，附带您所在的国家）。</li>
  <li><strong>保存期限</strong>：信件及其回信在写下 ${days} 天后删除。被举报的信件会转交审核，并与举报一起保留 ${reportDays} 天。</li>
  <li><strong>全部清除</strong>：在“信件”的菜单中可以选择“删除我的信”。您写下的所有内容会立即删除，包括收信人那里的副本。</li>
  <li>信件中不允许出现链接、联系方式和社交网络名称。</li>
</ul>`,
    support: ({ days }) => `<h2>信件如何运作？</h2>
<p>写一封信：它只会投递给世界某处的一个人，作为交换，您会收到别人写的下一封信。每封信只能收到一次回信。信件保存 ${days} 天；在“信件”菜单中选择“删除我的信”，可立即删除您写下的内容。</p>`,
  },
  ja: {
    legal: ({ days, reportDays }) => `<h2>手紙</h2>
<p>手紙はチャットとは仕組みが異なります。届けられ、読まれ、返事が届くまでのあいだ、当社のサーバーに保存されます。</p>
<ul>
  <li><strong>保管するもの</strong>：あなたの手紙と返事の本文、その日付、あなたの国、アプリの言語、デバイスのスクランブル化した識別子。通知を許可した場合は、手紙や返事が届いたことをお知らせするために、Apple がデバイスに割り当てるアドレスを保管します。</li>
  <li><strong>誰が読むか</strong>：手紙は1通につきひとりだけに届けられます。相手に見えるのは本文とあなたの国だけです。相手は一度だけ返事を書けます。</li>
  <li><strong>シェア</strong>：自分が書いた手紙は、アプリの外でシェアできます。あなたの手紙を受け取った人にシェア（あなたの国を添えた画像として）が提示されるのは、書くときに「シェアしてもよい」にチェックを入れた場合だけです。</li>
  <li><strong>保管期間</strong>：手紙とその返事は、書かれてから${days}日後に削除します。通報された手紙はモデレーションに送られ、通報とともに${reportDays}日間保管します。</li>
  <li><strong>すべて消去</strong>：「手紙」のメニューに「自分の手紙を消去」があります。あなたが書いたものはすべて、受け取った人の側も含めて、すぐに削除されます。</li>
  <li>手紙では、リンク、連絡先、SNSの名前は受け付けません。</li>
</ul>`,
    support: ({ days }) => `<h2>手紙の仕組みは？</h2>
<p>手紙を書くと、世界のどこかにいるひとりだけに届けられ、そのかわりに、ほかの誰かが次に書いた手紙があなたに届きます。手紙1通につき、返事は一度だけです。手紙は${days}日間保管されます。「手紙」のメニューの「自分の手紙を消去」で、あなたが書いたものをすぐに削除できます。</p>`,
  },
  ko: {
    legal: ({ days, reportDays }) => `<h2>편지</h2>
<p>편지는 채팅과 다르게 작동합니다. 전달되고, 읽히고, 답장을 받는 데 필요한 기간 동안 당사 서버에 저장됩니다.</p>
<ul>
  <li><strong>보관하는 것</strong>: 귀하의 편지와 답장의 내용, 날짜, 귀하의 국가, 앱의 언어, 기기의 스크램블 처리한 식별자. 알림을 허용하면, 편지나 답장이 도착했음을 알려 드리기 위해 Apple이 기기에 부여하는 주소를 보관합니다.</li>
  <li><strong>누가 읽는가</strong>: 각 편지는 단 한 사람에게만 전달되며, 그 사람은 내용과 귀하의 국가만 볼 수 있습니다. 그 사람은 한 번 답장할 수 있습니다.</li>
  <li><strong>공유</strong>: 자신이 쓴 편지는 앱 밖에서 공유할 수 있습니다. 귀하의 편지를 받은 사람에게는, 편지를 쓸 때 “공유해도 돼요”에 체크한 경우에만 공유(귀하의 국가가 표시된 이미지)가 제안됩니다.</li>
  <li><strong>보관 기간</strong>: 편지와 답장은 작성 후 ${days}일이 지나면 삭제됩니다. 신고된 편지는 검토를 위해 전달되며 신고와 함께 ${reportDays}일 동안 보관됩니다.</li>
  <li><strong>모두 지우기</strong>: “편지” 메뉴에 “내 편지 지우기”가 있습니다. 귀하가 쓴 모든 내용이, 받은 사람의 편지함에서도, 즉시 삭제됩니다.</li>
  <li>편지에서는 링크, 연락처, 소셜 네트워크 이름이 거부됩니다.</li>
</ul>`,
    support: ({ days }) => `<h2>편지는 어떻게 작동하나요?</h2>
<p>편지를 쓰면 세상 어딘가의 단 한 사람에게 전달되고, 그 대신 다른 사람이 쓴 다음 편지를 받게 됩니다. 편지 한 통에는 답장을 한 번만 받을 수 있습니다. 편지는 ${days}일 동안 보관됩니다. “편지” 메뉴의 “내 편지 지우기”를 누르면 귀하가 쓴 내용이 즉시 삭제됩니다.</p>`,
  },
  id: {
    legal: ({ days, reportDays }) => `<h2>Surat</h2>
<p>Surat bekerja dengan cara yang berbeda dari obrolan: surat disimpan di server kami selama diperlukan untuk diantarkan, dibaca, dan dibalas.</p>
<ul>
  <li><strong>Yang disimpan</strong>: teks surat dan balasan Anda, tanggalnya, negara Anda, bahasa aplikasi Anda, dan pengenal tersamar perangkat Anda. Jika Anda mengizinkan notifikasi, alamat yang diberikan Apple kepada perangkat Anda disimpan untuk memberi tahu Anda saat surat atau balasan tiba.</li>
  <li><strong>Siapa yang membacanya</strong>: setiap surat diantarkan kepada satu orang saja, yang melihat teksnya dan negara Anda, tidak ada yang lain. Orang itu dapat membalas satu kali.</li>
  <li><strong>Berbagi</strong>: Anda dapat membagikan surat Anda sendiri di luar aplikasi. Orang yang menerima surat Anda hanya ditawari untuk membagikannya, sebagai gambar dengan negara Anda, jika Anda mencentang “Boleh dibagikan” saat menulisnya.</li>
  <li><strong>Jangka waktu</strong>: surat dan balasannya dihapus ${days} hari setelah ditulis. Surat yang dilaporkan diteruskan ke moderasi dan disimpan ${reportDays} hari bersama laporannya.</li>
  <li><strong>Menghapus semuanya</strong>: di “Surat”, menu menawarkan “Hapus surat-suratku”. Semua yang Anda tulis langsung dihapus, termasuk dari kotak surat orang yang menerimanya.</li>
  <li>Tautan, informasi kontak, dan nama jejaring sosial ditolak di dalam surat.</li>
</ul>`,
    support: ({ days }) => `<h2>Bagaimana cara kerja surat?</h2>
<p>Tulis sepucuk surat: surat itu diantarkan kepada satu orang saja, di suatu tempat di dunia, dan sebagai gantinya Anda menerima surat berikutnya yang ditulis orang lain. Setiap surat hanya dapat menerima satu balasan. Surat disimpan ${days} hari; “Hapus surat-suratku”, di menu “Surat”, langsung menghapus apa yang Anda tulis.</p>`,
  },
  tr: {
    legal: ({ days, reportDays }) => `<h2>Mektuplar</h2>
<p>Mektuplar sohbetlerden farklı çalışır: teslim edilmeleri, okunmaları ve yanıtlanmaları için gereken süre boyunca sunucumuzda saklanır.</p>
<ul>
  <li><strong>Neler saklanır</strong>: mektuplarının ve yanıtlarının metni, tarihleri, ülken, uygulamanın dili ve cihazının karıştırılmış tanımlayıcısı. Bildirimlere izin verirsen, bir mektup ya da yanıt geldiğinde sana haber verebilmek için Apple’ın cihazına verdiği adres saklanır.</li>
  <li><strong>Kim okur</strong>: her mektup yalnızca tek bir kişiye teslim edilir; bu kişi mektubun metnini ve ülkeni görür, başka hiçbir şeyi görmez. Bir kez yanıt verebilir.</li>
  <li><strong>Paylaşım</strong>: kendi mektuplarını uygulama dışında paylaşabilirsin. Mektubunu alan kişiye onu paylaşma seçeneği (ülkenle birlikte bir görsel olarak) yalnızca yazarken “Paylaşılabilir” kutusunu işaretlediysen sunulur.</li>
  <li><strong>Süre</strong>: mektuplar ve yanıtları yazıldıktan ${days} gün sonra silinir. Şikâyet edilen bir mektup moderasyona iletilir ve şikâyetle birlikte ${reportDays} gün saklanır.</li>
  <li><strong>Her şeyi silmek</strong>: “Mektuplar” bölümünde menü “Mektuplarımı sil” seçeneğini sunar. Yazdığın her şey, alan kişilerin kutuları dahil, hemen silinir.</li>
  <li>Mektuplarda bağlantılar, iletişim bilgileri ve sosyal ağ adları kabul edilmez.</li>
</ul>`,
    support: ({ days }) => `<h2>Mektuplar nasıl çalışır?</h2>
<p>Bir mektup yaz: dünyanın bir yerindeki tek bir kişiye teslim edilir ve karşılığında başka birinin yazdığı bir sonraki mektubu alırsın. Her mektup yalnızca bir yanıt alabilir. Mektuplar ${days} gün saklanır; “Mektuplar” menüsündeki “Mektuplarımı sil” yazdıklarını hemen siler.</p>`,
  },
};
