/** English. The other languages follow this file sentence for sentence. */
export default {
  /** The language's own name, shown in the list of languages at the foot of the page. */
  name: "English",
  nav: { legal: "Rules and privacy", support: "Help and contact" },
  /** Stands in for the contact address when the server has none configured. */
  contactFallback: "the address shown on the app’s App Store page",
  legalTitle: "rules and privacy",
  supportTitle: "help and contact",
  legal: ({ contact, days, reportDays }) => `<h1>Rules and privacy</h1>
<p class="updated">Last updated: December 2026</p>

<h2>Rules of use</h2>
<ul>
  <li>Dearwho is for people aged 18 and over.</li>
  <li>There is no tolerance for harassment, threats, hate speech, sexual content, spam or scams.</li>
  <li>Any content that sexualises minors leads to a ban and may be reported to the authorities.</li>
  <li>A letter carries no way of reaching you elsewhere: no links, e-mail addresses, phone numbers, usernames or names of other apps. Do not share personal information (full name, address, bank details, passwords), yours or anyone else’s.</li>
  <li>You can report any letter or reply you receive. It disappears from your mailbox and you never exchange letters with that person again. Reports are reviewed within 24 hours; several reports lead to a suspension, and serious breaches to removal from the service.</li>
  <li>By using Dearwho you accept these rules. We may suspend access for anyone who breaks them.</li>
</ul>

<h2>What we process</h2>
<ul>
  <li><strong>Letters and replies</strong>: kept on our server so that they can be delivered and shown in the two mailboxes concerned. A letter is delivered to one person only, who can reply once. Letters and replies are deleted ${days} days after the letter was written, or earlier if you erase them.</li>
  <li><strong>Automatic checks</strong>: before a letter or a reply is sent, software looks for links, contact details, words from a list of abusive terms, and expressions suggesting that the writer may be in danger. Text that is turned down is not kept.</li>
  <li><strong>Reports</strong>: the reason, the letter, the reply when it is the reply that is reported, the country of the person reported, and scrambled identifiers of the two people. Kept for ${reportDays} days, then deleted.</li>
  <li><strong>Country</strong>: worked out from your IP address and shown to the person who receives your letter or your reply. The IP address itself is never shown and is not stored.</li>
  <li><strong>Device identifier</strong>: a random identifier created when the app is installed, kept in scrambled form. It names your mailbox and is used to apply blocks and suspensions. It is not an advertising identifier and is not linked to your name or to any account.</li>
  <li><strong>Notifications</strong>: if you allow them, we keep the address Apple gives your device so that we can tell you when a letter or a reply arrives. The notification is delivered by Apple’s service and shows the beginning of the text.</li>
  <li>No account, no name, no contact list, no advertising, no trackers, no analytics tools.</li>
</ul>

<h2>Who receives it</h2>
<ul>
  <li>The person your letter is delivered to reads it and sees your country. The person whose letter you answer reads your reply and sees your country.</li>
  <li>Apple delivers the notifications.</li>
  <li>Our hosting provider runs the server; it may be located outside your country.</li>
  <li>We sell nothing and share nothing with advertisers. We may pass information on to the authorities where the law requires it.</li>
</ul>

<h2>Your rights</h2>
<p>In the app, <strong>Erase my letters</strong> deletes at once every letter and reply you wrote, and your mailbox. You can also ask what we hold about your device, or ask us to delete it, by writing to ${contact}. Deleting the app removes the identifier from your device.</p>

<h2>Contact</h2>
<p>Questions, reports or requests about your data: ${contact}.</p>`,
  support: ({ contact, legalHref }) => `<h1>Help and contact</h1>
<h2>Contact us</h2>
<p>Write to ${contact}. We answer reports of abuse within 24 hours.</p>

<h2>How does it work?</h2>
<p>You write a short letter. It is delivered to one person, somewhere in the world, who can answer it once. In exchange, the next letter written by someone else is delivered to you. Nobody sees anything about you but your country.</p>

<h2>I sent a letter and received nothing</h2>
<p>A letter comes to you as soon as someone else posts one. When few people are writing, this can take a while: leave the app, you will get a notification when it arrives.</p>

<h2>A letter or a reply is out of line</h2>
<p>Open it, tap <strong>Report</strong> and choose a reason. It disappears from your mailbox, you never exchange letters with that person again, and what they wrote is sent to moderation. If it was a letter, another one will come to you.</p>

<h2>My letter was not sent</h2>
<p>Letters cannot contain links, e-mail addresses, phone numbers, usernames or names of other apps, nor abusive words. If your letter mentioned wanting to hurt yourself, it was not sent to a stranger, who might not know how to answer: the app shows you where to find trained listeners, free of charge. In an emergency, call your local emergency number.</p>

<h2>I am not getting notifications</h2>
<p>Check that notifications are allowed for Dearwho in your iPhone’s Settings. They are only sent when a letter or a reply arrives for you.</p>

<h2>My access is suspended</h2>
<p>Several different people reported what you wrote. The suspension lifts on its own on the date shown in the app. If you think it is a mistake, write to us.</p>

<h2>What do you keep about me?</h2>
<p>No account and no name. The details are on the <a href="${legalHref}">rules and privacy</a> page.</p>`,
};
