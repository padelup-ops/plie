/** English. The other languages follow this file sentence for sentence. */
export default {
  /** The language's own name, shown in the list of languages at the foot of the page. */
  name: "English",
  nav: { legal: "Rules and privacy", support: "Help and contact" },
  /** Stands in for the contact address when the server has none configured. */
  contactFallback: "the address shown on the app’s App Store page",
  legalTitle: "rules and privacy",
  supportTitle: "help and contact",
  legal: ({ contact, days, letters }) => `<h1>Rules and privacy</h1>
<p class="updated">Last updated: December 2026</p>

<h2>Rules of use</h2>
<ul>
  <li>Somewho is for people aged 18 and over.</li>
  <li>Before every chat you see the other person’s card (nickname, country, interests) and you accept or pass. The chat only opens when everyone accepts.</li>
  <li>There is no tolerance for harassment, threats, hate speech, unsolicited sexual content, spam or scams.</li>
  <li>Any content that sexualises minors leads to a ban and may be reported to the authorities.</li>
  <li>Do not share personal information (full name, address, bank details, passwords), yours or anyone else’s.</li>
  <li>You can report anyone you are talking to, at any time, from the chat. You leave the chat and are not matched with that person again. Reports are reviewed within 24 hours; several reports lead to a temporary ban, and serious breaches to removal from the service.</li>
  <li><strong>Block</strong>. Block only: you will never be matched with this person again and their messages disappear from your screen. Nothing is sent to moderation.</li>
  <li>By using Somewho you accept these rules. We may suspend access for anyone who breaks them.</li>
</ul>

<h2>What we process</h2>
<ul>
  <li><strong>Messages</strong>: relayed by the server to the other people in the chat, without being stored. The last 40 messages of a chat are held in memory while it lasts, so that an app that comes back can catch up. They are written to disk only if someone in the chat reports it, so that the report can be reviewed.</li>
  <li><strong>Voice messages</strong>: optional, and only exchanged between people who have both switched them on. A voice message lasts 30 seconds at most. The server holds it in memory while the chat lasts, so that it can be listened to, then erases it. It is written to disk only if someone in the chat reports it, so that the report can be reviewed, and is deleted with the report. The app uses the microphone only while you record.</li>
  <li><strong>Reports</strong>: the reason, the last messages of the chat, the country of the person reported, and scrambled identifiers of the two people. Kept for ${days} days, then deleted.</li>
  <li><strong>Card</strong>: the nickname and interests you choose. With your country, they are shown to the people you are proposed to and chat with. They stay on your device; the server only holds them in memory while you are connected. The nickname of a reported person is kept with the report.</li>
  <li><strong>Country</strong>: worked out from your IP address and shown to the people you talk to. The IP address itself is never shown, and is only kept in scrambled form, in memory, to apply bans.</li>
  <li><strong>Device identifier</strong>: a random identifier created when the app is installed, kept in scrambled form, used only to apply blocks and bans. It is not an advertising identifier and is not linked to your name or to any account.</li>
  <li><strong>Notifications</strong>: if you allow them, the address Apple gives your device for notifications is held in memory for the length of your session. When you leave the app during a chat, your place is kept for a few minutes and the messages you receive are sent to you as notifications through Apple’s service, text included.</li>
  <li>No account, no name, no contact list, no chat history, no advertising, no trackers, no analytics tools.</li>
</ul>

<h2>Who receives it</h2>
<ul>
  <li>The people in your chat receive your messages and see your country.</li>
  <li>Apple delivers the notifications.</li>
  <li>Our hosting provider runs the server; it may be located outside your country.</li>
  <li>We sell nothing and share nothing with advertisers. We may pass information on to the authorities where the law requires it.</li>
</ul>

${letters}

<h2>Somewho Plus</h2>
<p>Somewho Plus is a set of paid options sold in the iPhone app: a monthly subscription that renews automatically, or a 24-hour pass paid once. The price is shown in the app before you buy. Everything else in the app stays free.</p>
<p>Payment goes through your Apple account; we never see your payment details. The subscription renews at the same price until you cancel it, at least 24 hours before the end of the period, in the settings of your Apple account. A pass does not renew. Refunds are requested from Apple.</p>
<p>To switch the options on, the app sends our server the proof of purchase issued by Apple (a signed receipt naming the product and its dates, without your name or payment details). The server checks it and does not keep it.</p>
<p>Purchases are covered by Apple's standard licence agreement: <a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/">Terms of Use (EULA)</a>. The rules of use apply in the same way with or without the options.</p>
<h2>Your rights</h2>
<p>You can ask what we hold about your device, and ask for it to be deleted, by writing to ${contact}. Since there is no account, tell us the date and approximate time of the chat concerned. Deleting the app removes the identifier from your device.</p>

<h2>Contact</h2>
<p>Questions, reports or requests about your data: ${contact}.</p>`,
  support: ({ contact, legalHref, letters }) => `<h1>Help and contact</h1>
<h2>Contact us</h2>
<p>Write to ${contact}. We answer reports of abuse within 24 hours.</p>

<h2>Someone is behaving badly</h2>
<p>In the chat, tap <strong>Report</strong> at the top right, choose a reason (and, in a group, the person), then confirm. You leave the chat at once and are not matched with that person again. The last messages are sent to moderation.</p>

<h2>I left the app: is my chat lost?</h2>
<p>No. Your place is kept for 10 minutes. On iPhone, with notifications allowed, each message reaches you as a notification; open the app again and the chat is there with what you missed.</p>

<h2>I am not getting notifications</h2>
<p>Check that notifications are allowed for Somewho in your iPhone’s Settings. They are only sent while a chat is in progress, or while you are waiting for one.</p>

<h2>My access is suspended</h2>
<p>Several different people reported you within a short time. The suspension lifts on its own at the time shown in the app. If you think it is a mistake, write to us.</p>

<h2>What do you keep about me?</h2>
<p>No account, no name, no history. The details are on the <a href="${legalHref}">rules and privacy</a> page.</p>

${letters}`,
};
