/** German. Follows en.js sentence for sentence. */
export default {
  /** The language's own name, shown in the list of languages at the foot of the page. */
  name: "Deutsch",
  nav: { legal: "Regeln und Datenschutz", support: "Hilfe und Kontakt" },
  /** Stands in for the contact address when the server has none configured. */
  contactFallback: "die auf der Seite der App im App Store angegebene Adresse",
  legalTitle: "Regeln und Datenschutz",
  supportTitle: "Hilfe und Kontakt",
  legal: ({ contact, days, letters }) => `<h1>Regeln und Datenschutz</h1>
<p class="updated">Zuletzt aktualisiert: Dezember 2026</p>

<h2>Nutzungsregeln</h2>
<ul>
  <li>Somewho ist für Personen ab 18 Jahren.</li>
  <li>Vor jedem Chat sehen Sie die Karte der anderen Person (Spitzname, Land, Interessen) und sagen zu oder gehen weiter. Der Chat beginnt erst, wenn alle zusagen.</li>
  <li>Es gibt keine Toleranz für Belästigung, Drohungen, Hassrede, unaufgeforderte sexuelle Inhalte, Spam oder Betrug.</li>
  <li>Jeder Inhalt, der Minderjährige sexualisiert, führt zu einer Sperre und kann den Behörden gemeldet werden.</li>
  <li>Teile keine persönlichen Informationen (vollständiger Name, Adresse, Bankdaten, Passwörter), weder deine eigenen noch die anderer.</li>
  <li>Du kannst jede Person, mit der du dich unterhältst, jederzeit aus dem Chat heraus melden. Du verlässt den Chat und wirst nicht wieder mit dieser Person zusammengebracht. Meldungen werden innerhalb von 24 Stunden geprüft; mehrere Meldungen führen zu einer vorübergehenden Sperre, schwere Verstöße zum Ausschluss vom Dienst.</li>
  <li><strong>Blockieren</strong>. Nur blockieren: Du wirst nie wieder mit dieser Person verbunden und ihre Nachrichten verschwinden von deinem Bildschirm. An die Moderation wird nichts gesendet.</li>
  <li>Mit der Nutzung von Somewho akzeptierst du diese Regeln. Wir können den Zugang jeder Person aussetzen, die gegen sie verstößt.</li>
</ul>

<h2>Was wir verarbeiten</h2>
<ul>
  <li><strong>Nachrichten</strong>: werden vom Server an die anderen Personen im Chat weitergeleitet, ohne gespeichert zu werden. Die letzten 40 Nachrichten eines Chats werden für dessen Dauer im Arbeitsspeicher gehalten, damit eine App, die zurückkehrt, das Verpasste nachholen kann. Auf einen Datenträger geschrieben werden sie nur, wenn jemand im Chat ihn meldet, damit die Meldung geprüft werden kann.</li>
  <li><strong>Sprachnachrichten</strong>: freiwillig und nur zwischen Personen, die sie beide eingeschaltet haben. Eine Sprachnachricht dauert höchstens 30 Sekunden. Der Server hält sie im Arbeitsspeicher, solange der Chat läuft, damit sie angehört werden kann, und löscht sie danach. Auf die Festplatte geschrieben wird sie nur, wenn jemand im Chat ihn meldet, damit die Meldung geprüft werden kann; sie wird zusammen mit der Meldung gelöscht. Die App verwendet das Mikrofon nur, während Sie aufnehmen.</li>
  <li><strong>Meldungen</strong>: der Grund, die letzten Nachrichten des Chats, das Land der gemeldeten Person und verschleierte Kennungen der beiden Personen. Sie werden ${days} Tage aufbewahrt und dann gelöscht.</li>
  <li><strong>Karte</strong>: der Spitzname und die Interessen, die Sie wählen. Zusammen mit Ihrem Land werden sie den Personen gezeigt, denen Sie vorgeschlagen werden und mit denen Sie chatten. Sie bleiben auf Ihrem Gerät; der Server hält sie nur im Arbeitsspeicher, solange Sie verbunden sind. Der Spitzname einer gemeldeten Person wird mit der Meldung aufbewahrt.</li>
  <li><strong>Land</strong>: wird aus deiner IP-Adresse ermittelt und den Personen angezeigt, mit denen du dich unterhältst. Die IP-Adresse selbst wird nie angezeigt und nur in verschleierter Form im Arbeitsspeicher gehalten, um Sperren durchzusetzen.</li>
  <li><strong>Gerätekennung</strong>: eine zufällige Kennung, die bei der Installation der App erstellt, in verschleierter Form aufbewahrt und ausschließlich dazu verwendet wird, Blockierungen und Sperren durchzusetzen. Sie ist keine Werbekennung und weder mit deinem Namen noch mit einem Konto verknüpft.</li>
  <li><strong>Mitteilungen</strong>: Wenn du sie erlaubst, wird die Adresse, die Apple deinem Gerät für Mitteilungen zuweist, für die Dauer deiner Sitzung im Arbeitsspeicher gehalten. Wenn du die App während eines Chats verlässt, bleibt dein Platz einige Minuten lang erhalten, und die Nachrichten, die du erhältst, werden dir über den Dienst von Apple als Mitteilungen gesendet, einschließlich des Textes.</li>
  <li>Kein Konto, kein Name, keine Kontaktliste, kein Chatverlauf, keine Werbung, keine Tracker, keine Analysetools.</li>
</ul>

<h2>Wer es erhält</h2>
<ul>
  <li>Die Personen in deinem Chat erhalten deine Nachrichten und sehen dein Land.</li>
  <li>Apple stellt die Mitteilungen zu.</li>
  <li>Unser Hosting-Anbieter betreibt den Server; er kann sich außerhalb deines Landes befinden.</li>
  <li>Wir verkaufen nichts und teilen nichts mit Werbetreibenden. Wir können Informationen an die Behörden weitergeben, wenn das Gesetz es verlangt.</li>
</ul>

${letters}

<h2>Somewho Plus</h2>
<p>Somewho Plus ist ein Paket kostenpflichtiger Optionen, die in der iPhone-App verkauft werden: ein Monatsabonnement, das sich automatisch verlängert, oder ein 24-Stunden-Pass, der einmalig bezahlt wird. Der Preis wird in der App vor dem Kauf angezeigt. Alles andere in der App bleibt kostenlos.</p>
<p>Die Zahlung läuft über deinen Apple-Account; deine Zahlungsdaten sehen wir nie. Das Abonnement verlängert sich zum gleichen Preis, bis du es kündigst, und zwar mindestens 24 Stunden vor Ende des Zeitraums in den Einstellungen deines Apple-Accounts. Ein Pass verlängert sich nicht. Erstattungen werden bei Apple beantragt.</p>
<p>Um die Optionen freizuschalten, sendet die App unserem Server den von Apple ausgestellten Kaufnachweis (einen signierten Beleg, der das Produkt und die zugehörigen Datumsangaben nennt, ohne deinen Namen oder deine Zahlungsdaten). Der Server prüft ihn und bewahrt ihn nicht auf.</p>
<p>Für Käufe gilt der Standard-Lizenzvertrag von Apple: <a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/">Nutzungsbedingungen (EULA)</a>. Die Nutzungsregeln gelten mit oder ohne die Optionen in gleicher Weise.</p>
<h2>Deine Rechte</h2>
<p>Du kannst fragen, was uns über dein Gerät vorliegt, und um dessen Löschung bitten, indem du an ${contact} schreibst. Da es kein Konto gibt, nenne uns das Datum und die ungefähre Uhrzeit des betreffenden Chats. Wenn du die App löschst, wird die Kennung von deinem Gerät entfernt.</p>

<h2>Kontakt</h2>
<p>Fragen, Meldungen oder Anfragen zu deinen Daten: ${contact}.</p>`,
  support: ({ contact, legalHref, letters }) => `<h1>Hilfe und Kontakt</h1>
<h2>Kontaktiere uns</h2>
<p>Schreib an ${contact}. Auf Meldungen von Missbrauch antworten wir innerhalb von 24 Stunden.</p>

<h2>Jemand benimmt sich schlecht</h2>
<p>Tippe im Chat oben rechts auf <strong>Melden</strong>, wähle einen Grund (und in einer Gruppe die Person) und bestätige dann. Du verlässt den Chat sofort und wirst nicht wieder mit dieser Person zusammengebracht. Die letzten Nachrichten werden an die Moderation gesendet.</p>

<h2>Ich habe die App verlassen: Ist mein Chat verloren?</h2>
<p>Nein. Dein Platz bleibt 10 Minuten lang erhalten. Auf dem iPhone erreicht dich, wenn Mitteilungen erlaubt sind, jede Nachricht als Mitteilung; öffne die App wieder, und der Chat ist da, mit dem, was du verpasst hast.</p>

<h2>Ich bekomme keine Mitteilungen</h2>
<p>Prüfe, ob Mitteilungen für Somewho in den Einstellungen deines iPhone erlaubt sind. Sie werden nur gesendet, während ein Chat läuft oder während du auf einen wartest.</p>

<h2>Mein Zugang ist ausgesetzt</h2>
<p>Mehrere verschiedene Personen haben dich innerhalb kurzer Zeit gemeldet. Die Aussetzung endet von selbst zu der in der App angezeigten Uhrzeit. Wenn du glaubst, dass es ein Irrtum ist, schreib uns.</p>

<h2>Was bewahrt ihr über mich auf?</h2>
<p>Kein Konto, kein Name, kein Verlauf. Die Einzelheiten stehen auf der Seite <a href="${legalHref}">Regeln und Datenschutz</a>.</p>

${letters}`,
};
