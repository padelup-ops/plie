/** Italian. Follows en.js sentence for sentence. */
export default {
  /** The language's own name, shown in the list of languages at the foot of the page. */
  name: "Italiano",
  nav: { legal: "Regole e privacy", support: "Aiuto e contatti" },
  /** Stands in for the contact address when the server has none configured. */
  contactFallback: "l’indirizzo indicato nella pagina dell’app sull’App Store",
  legalTitle: "regole e privacy",
  supportTitle: "aiuto e contatti",
  legal: ({ contact, days, letters }) => `<h1>Regole e privacy</h1>
<p class="updated">Ultimo aggiornamento: dicembre 2026</p>

<h2>Regole d’uso</h2>
<ul>
  <li>Somewho è per persone dai 18 anni in su.</li>
  <li>Prima di ogni chat vede la scheda dell’altra persona (soprannome, paese, interessi) e accetta o passa. La chat si apre solo se tutti accettano.</li>
  <li>Non c’è alcuna tolleranza per molestie, minacce, incitamento all’odio, contenuti sessuali non richiesti, spam o truffe.</li>
  <li>Qualsiasi contenuto che sessualizzi minori comporta un ban e può essere segnalato alle autorità.</li>
  <li>Non condividere informazioni personali (nome completo, indirizzo, coordinate bancarie, password), né tue né di altri.</li>
  <li>Puoi segnalare qualsiasi persona con cui stai parlando, in qualsiasi momento, dalla chat. Esci dalla chat e non vieni più abbinato a quella persona. Le segnalazioni vengono esaminate entro 24 ore; più segnalazioni comportano un ban temporaneo, e le violazioni gravi l’esclusione dal servizio.</li>
  <li><strong>Blocca</strong>. Solo bloccare: non verrai mai più messo in contatto con questa persona e i suoi messaggi spariscono dal tuo schermo. Nulla viene inviato alla moderazione.</li>
  <li>Usando Somewho accetti queste regole. Possiamo sospendere l’accesso a chiunque le violi.</li>
</ul>

<h2>Che cosa trattiamo</h2>
<ul>
  <li><strong>Messaggi</strong>: inoltrati dal server alle altre persone della chat, senza essere salvati. Gli ultimi 40 messaggi di una chat sono tenuti in memoria finché dura, in modo che un’app che ritorna possa rimettersi in pari. Vengono scritti su disco solo se qualcuno nella chat la segnala, in modo che la segnalazione possa essere esaminata.</li>
  <li><strong>Messaggi vocali</strong>: facoltativi, e scambiati solo tra persone che li hanno attivati entrambe. Un messaggio vocale dura al massimo 30 secondi. Il server lo tiene in memoria finché dura la chat, perché possa essere ascoltato, poi lo cancella. Viene scritto su disco solo se qualcuno nella chat la segnala, perché la segnalazione possa essere esaminata, e viene eliminato con la segnalazione. L’app usa il microfono solo mentre registri.</li>
  <li><strong>Segnalazioni</strong>: il motivo, gli ultimi messaggi della chat, il paese della persona segnalata e identificativi offuscati delle due persone. Conservate per ${days} giorni, poi eliminate.</li>
  <li><strong>Scheda</strong>: il soprannome e gli interessi che sceglie. Insieme al suo paese, sono mostrati alle persone a cui viene proposto e con cui chatta. Restano sul suo dispositivo; il server li tiene solo in memoria finché è connesso. Il soprannome di una persona segnalata è conservato con la segnalazione.</li>
  <li><strong>Paese</strong>: ricavato dal tuo indirizzo IP e mostrato alle persone con cui parli. L’indirizzo IP in sé non viene mai mostrato, ed è tenuto solo in forma offuscata, in memoria, per applicare i ban.</li>
  <li><strong>Identificativo del dispositivo</strong>: un identificativo casuale creato quando l’app viene installata, conservato in forma offuscata, usato solo per applicare blocchi e ban. Non è un identificativo pubblicitario e non è collegato al tuo nome né ad alcun account.</li>
  <li><strong>Notifiche</strong>: se le consenti, l’indirizzo che Apple assegna al tuo dispositivo per le notifiche è tenuto in memoria per la durata della tua sessione. Quando esci dall’app durante una chat, il tuo posto viene mantenuto per qualche minuto e i messaggi che ricevi ti vengono inviati come notifiche tramite il servizio di Apple, testo compreso.</li>
  <li>Nessun account, nessun nome, nessun elenco di contatti, nessuna cronologia delle chat, nessuna pubblicità, nessun tracker, nessuno strumento di analisi.</li>
</ul>

<h2>Chi lo riceve</h2>
<ul>
  <li>Le persone nella tua chat ricevono i tuoi messaggi e vedono il tuo paese.</li>
  <li>Apple recapita le notifiche.</li>
  <li>Il nostro fornitore di hosting gestisce il server; può trovarsi fuori dal tuo paese.</li>
  <li>Non vendiamo nulla e non condividiamo nulla con gli inserzionisti. Possiamo trasmettere informazioni alle autorità quando la legge lo richiede.</li>
</ul>

${letters}

<h2>Somewho Plus</h2>
<p>Somewho Plus è un insieme di opzioni a pagamento vendute nell’app per iPhone: un abbonamento mensile che si rinnova automaticamente, oppure un pass di 24 ore pagato una sola volta. Il prezzo è indicato nell’app prima dell’acquisto. Tutto il resto dell’app rimane gratuito.</p>
<p>Il pagamento passa attraverso il tuo account Apple; non vediamo mai i tuoi dati di pagamento. L’abbonamento si rinnova allo stesso prezzo finché non lo annulli, almeno 24 ore prima della fine del periodo, nelle impostazioni del tuo account Apple. Un pass non si rinnova. I rimborsi vanno richiesti ad Apple.</p>
<p>Per attivare le opzioni, l’app invia al nostro server la prova d’acquisto rilasciata da Apple (una ricevuta firmata che indica il prodotto e le relative date, senza il tuo nome né i tuoi dati di pagamento). Il server la verifica e non la conserva.</p>
<p>Gli acquisti sono regolati dal contratto di licenza standard di Apple: <a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/">Condizioni d’uso (EULA)</a>. Le regole d’uso si applicano allo stesso modo con o senza le opzioni.</p>
<h2>I tuoi diritti</h2>
<p>Puoi chiedere che cosa conserviamo riguardo al tuo dispositivo, e chiederne l’eliminazione, scrivendoci tramite ${contact}. Poiché non c’è alcun account, indicaci la data e l’ora approssimativa della chat interessata. Eliminare l’app rimuove l’identificativo dal tuo dispositivo.</p>

<h2>Contatti</h2>
<p>Domande, segnalazioni o richieste sui tuoi dati: ${contact}.</p>`,
  support: ({ contact, legalHref, letters }) => `<h1>Aiuto e contatti</h1>
<h2>Contattaci</h2>
<p>Scrivici tramite ${contact}. Rispondiamo alle segnalazioni di abusi entro 24 ore.</p>

<h2>Qualcuno si comporta male</h2>
<p>Nella chat, tocca <strong>Segnala</strong> in alto a destra, scegli un motivo (e, in un gruppo, la persona), poi conferma. Esci subito dalla chat e non vieni più abbinato a quella persona. Gli ultimi messaggi vengono inviati alla moderazione.</p>

<h2>Ho lasciato l’app: la mia chat è persa?</h2>
<p>No. Il tuo posto viene mantenuto per 10 minuti. Su iPhone, con le notifiche consentite, ogni messaggio ti arriva come notifica; riapri l’app e la chat è lì, con ciò che hai perso.</p>

<h2>Non ricevo le notifiche</h2>
<p>Controlla che le notifiche siano consentite per Somewho nelle Impostazioni del tuo iPhone. Vengono inviate solo mentre una chat è in corso, o mentre ne stai aspettando una.</p>

<h2>Il mio accesso è sospeso</h2>
<p>Più persone diverse ti hanno segnalato in poco tempo. La sospensione termina da sola all’ora indicata nell’app. Se pensi che sia un errore, scrivici.</p>

<h2>Che cosa conservate su di me?</h2>
<p>Nessun account, nessun nome, nessuna cronologia. I dettagli sono nella pagina <a href="${legalHref}">regole e privacy</a>.</p>

${letters}`,
};
