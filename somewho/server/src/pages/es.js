/** Spanish. Follows en.js sentence for sentence. */
export default {
  /** The language's own name, shown in the list of languages at the foot of the page. */
  name: "Español",
  nav: { legal: "Normas y privacidad", support: "Ayuda y contacto" },
  /** Stands in for the contact address when the server has none configured. */
  contactFallback: "la dirección indicada en la página de la app en el App Store",
  legalTitle: "normas y privacidad",
  supportTitle: "ayuda y contacto",
  legal: ({ contact, days, letters }) => `<h1>Normas y privacidad</h1>
<p class="updated">Última actualización: diciembre de 2026</p>

<h2>Normas de uso</h2>
<ul>
  <li>Somewho es para personas de 18 años o más.</li>
  <li>Antes de cada chat usted ve la ficha de la otra persona (apodo, país, intereses) y acepta o pasa. El chat solo se abre si todos aceptan.</li>
  <li>No se toleran el acoso, las amenazas, el discurso de odio, el contenido sexual no solicitado, el spam ni las estafas.</li>
  <li>Cualquier contenido que sexualice a menores conlleva una expulsión y puede ser reportado a las autoridades.</li>
  <li>No compartas información personal (nombre completo, dirección, datos bancarios, contraseñas), ni tuya ni de otras personas.</li>
  <li>Puedes reportar a cualquier persona con la que estés hablando, en cualquier momento, desde el chat. Sales del chat y no se te vuelve a emparejar con esa persona. Los reportes se revisan en un plazo de 24 horas; varios reportes conllevan una expulsión temporal, y las infracciones graves, la exclusión del servicio.</li>
  <li><strong>Bloquear</strong>. Solo bloquear: no volverás a coincidir con esta persona y sus mensajes desaparecen de tu pantalla. No se envía nada a moderación.</li>
  <li>Al usar Somewho aceptas estas normas. Podemos suspender el acceso de cualquier persona que las incumpla.</li>
</ul>

<h2>Lo que tratamos</h2>
<ul>
  <li><strong>Mensajes</strong>: el servidor los retransmite a las demás personas del chat, sin almacenarlos. Los últimos 40 mensajes de un chat se guardan en memoria mientras este dura, para que una app que vuelve pueda ponerse al día. Solo se escriben en disco si alguien del chat lo reporta, para que el reporte pueda revisarse.</li>
  <li><strong>Mensajes de voz</strong>: opcionales, y solo se intercambian entre personas que los han activado las dos. Un mensaje de voz dura 30 segundos como máximo. El servidor lo guarda en memoria mientras dura la conversación, para que pueda escucharse, y después lo borra. Solo se escribe en disco si alguien de la conversación la denuncia, para poder revisar la denuncia, y se elimina con ella. La app solo usa el micrófono mientras grabas.</li>
  <li><strong>Reportes</strong>: el motivo, los últimos mensajes del chat, el país de la persona reportada e identificadores ofuscados de las dos personas. Se conservan ${days} días y luego se eliminan.</li>
  <li><strong>Ficha</strong>: el apodo y los intereses que usted elige. Junto con su país, se muestran a las personas a las que se le propone y con las que chatea. Permanecen en su dispositivo; el servidor solo los guarda en memoria mientras está conectado. El apodo de una persona denunciada se conserva con la denuncia.</li>
  <li><strong>País</strong>: se deduce de tu dirección IP y se muestra a las personas con las que hablas. La dirección IP en sí nunca se muestra, y solo se guarda de forma ofuscada, en memoria, para aplicar las expulsiones.</li>
  <li><strong>Identificador del dispositivo</strong>: un identificador aleatorio que se crea al instalar la app, se conserva de forma ofuscada y se usa únicamente para aplicar los bloqueos y las expulsiones. No es un identificador publicitario y no está vinculado a tu nombre ni a ninguna cuenta.</li>
  <li><strong>Notificaciones</strong>: si las permites, la dirección que Apple asigna a tu dispositivo para las notificaciones se guarda en memoria durante tu sesión. Cuando sales de la app durante un chat, tu lugar se guarda unos minutos y los mensajes que recibes se te envían como notificaciones a través del servicio de Apple, texto incluido.</li>
  <li>Sin cuenta, sin nombre, sin lista de contactos, sin historial de chats, sin publicidad, sin rastreadores, sin herramientas de analítica.</li>
</ul>

<h2>Quién lo recibe</h2>
<ul>
  <li>Las personas de tu chat reciben tus mensajes y ven tu país.</li>
  <li>Apple entrega las notificaciones.</li>
  <li>Nuestro proveedor de alojamiento opera el servidor; puede estar ubicado fuera de tu país.</li>
  <li>No vendemos nada ni compartimos nada con anunciantes. Podemos transmitir información a las autoridades cuando la ley lo exija.</li>
</ul>

${letters}

<h2>Somewho Plus</h2>
<p>Somewho Plus es un conjunto de opciones de pago que se venden en la app para iPhone: una suscripción mensual que se renueva automáticamente, o un pase de 24 horas que se paga una sola vez. El precio se muestra en la app antes de la compra. Todo lo demás en la app sigue siendo gratuito.</p>
<p>El pago se realiza a través de tu cuenta de Apple; nunca vemos tus datos de pago. La suscripción se renueva al mismo precio hasta que la canceles, al menos 24 horas antes del final del periodo, en los ajustes de tu cuenta de Apple. Un pase no se renueva. Los reembolsos se solicitan a Apple.</p>
<p>Para activar las opciones, la app envía a nuestro servidor el comprobante de compra emitido por Apple (un recibo firmado que indica el producto y sus fechas, sin tu nombre ni tus datos de pago). El servidor lo verifica y no lo conserva.</p>
<p>Las compras se rigen por el contrato de licencia estándar de Apple: <a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/">Términos de uso (EULA)</a>. Las normas de uso se aplican de la misma manera con o sin las opciones.</p>
<h2>Tus derechos</h2>
<p>Puedes preguntar qué conservamos acerca de tu dispositivo, y pedir que se elimine, escribiendo a ${contact}. Como no hay cuenta, indícanos la fecha y la hora aproximada del chat en cuestión. Eliminar la app borra el identificador de tu dispositivo.</p>

<h2>Contacto</h2>
<p>Preguntas, reportes o solicitudes sobre tus datos: ${contact}.</p>`,
  support: ({ contact, legalHref, letters }) => `<h1>Ayuda y contacto</h1>
<h2>Contáctanos</h2>
<p>Escribe a ${contact}. Respondemos a los reportes de abuso en un plazo de 24 horas.</p>

<h2>Alguien se está comportando mal</h2>
<p>En el chat, toca <strong>Denunciar</strong> arriba a la derecha, elige un motivo (y, en un grupo, la persona) y luego confirma. Sales del chat de inmediato y no se te vuelve a emparejar con esa persona. Los últimos mensajes se envían a moderación.</p>

<h2>Salí de la app: ¿se perdió mi chat?</h2>
<p>No. Tu lugar se guarda durante 10 minutos. En iPhone, con las notificaciones permitidas, cada mensaje te llega como notificación; vuelve a abrir la app y el chat está ahí, con lo que te perdiste.</p>

<h2>No recibo notificaciones</h2>
<p>Comprueba que las notificaciones estén permitidas para Somewho en los Ajustes de tu iPhone. Solo se envían mientras hay un chat en curso, o mientras esperas uno.</p>

<h2>Mi acceso está suspendido</h2>
<p>Varias personas distintas te reportaron en poco tiempo. La suspensión se levanta sola a la hora que se muestra en la app. Si crees que es un error, escríbenos.</p>

<h2>¿Qué se guarda sobre mí?</h2>
<p>Sin cuenta, sin nombre, sin historial. Los detalles están en la página de <a href="${legalHref}">normas y privacidad</a>.</p>

${letters}`,
};
