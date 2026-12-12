/** Turkish. Follows en.js sentence for sentence. */
export default {
  /** The language's own name, shown in the list of languages at the foot of the page. */
  name: "Türkçe",
  nav: { legal: "Kurallar ve gizlilik", support: "Yardım ve iletişim" },
  /** Stands in for the contact address when the server has none configured. */
  contactFallback: "uygulamanın App Store sayfasında belirtilen adres",
  legalTitle: "kurallar ve gizlilik",
  supportTitle: "yardım ve iletişim",
  legal: ({ contact, days, letters }) => `<h1>Kurallar ve gizlilik</h1>
<p class="updated">Son güncelleme: Aralık 2026</p>

<h2>Kullanım kuralları</h2>
<ul>
  <li>Somewho 18 yaş ve üzerindeki kişiler içindir.</li>
  <li>Her sohbetten önce karşınızdaki kişinin kartını (takma ad, ülke, ilgi alanları) görür, kabul eder ya da geçersiniz. Sohbet yalnızca herkes kabul ederse başlar.</li>
  <li>Tacize, tehditlere, nefret söylemine, istenmeyen cinsel içeriğe, spama veya dolandırıcılığa tolerans gösterilmez.</li>
  <li>Reşit olmayanları cinselleştiren her içerik yasaklamaya yol açar ve yetkili makamlara bildirilebilir.</li>
  <li>Kişisel bilgileri (tam ad, adres, banka bilgileri, parolalar) paylaşma; ne kendininkileri ne de başkasınınkileri.</li>
  <li>Konuştuğun herhangi birini, istediğin zaman, sohbetin içinden bildirebilirsin. Sohbetten ayrılırsın ve o kişiyle bir daha eşleştirilmezsin. Şikâyetler 24 saat içinde incelenir; birkaç şikâyet geçici yasaklamaya, ciddi ihlaller ise hizmetten çıkarılmaya yol açar.</li>
  <li><strong>Engelle</strong>. Yalnızca engelle: bu kişiyle bir daha asla eşleştirilmezsin ve mesajları ekranından kaybolur. Moderasyona hiçbir şey iletilmez.</li>
  <li>Somewho’yu kullanarak bu kuralları kabul etmiş olursun. Kuralları çiğneyen herkesin erişimini askıya alabiliriz.</li>
</ul>

<h2>Neleri işliyoruz</h2>
<ul>
  <li><strong>Mesajlar</strong>: sunucu tarafından sohbetteki diğer kişilere iletilir, saklanmaz. Bir sohbetin son 40 mesajı, geri dönen bir uygulamanın kaçırdıklarını alabilmesi için sohbet sürdüğü sürece bellekte tutulur. Diske yalnızca sohbetteki biri o sohbeti bildirirse, şikâyetin incelenebilmesi için yazılır.</li>
  <li><strong>Sesli mesajlar</strong>: isteğe bağlıdır ve yalnızca ikisi de açmış olan kişiler arasında gönderilir. Bir sesli mesaj en fazla 30 saniye sürer. Sunucu, dinlenebilmesi için sohbet sürdüğü sürece bellekte tutar, sonra siler. Yalnızca sohbetteki biri şikâyet ederse, şikâyetin incelenebilmesi için diske yazılır ve şikâyetle birlikte silinir. Uygulama mikrofonu yalnızca sen kayıt yaparken kullanır.</li>
  <li><strong>Şikâyetler</strong>: neden, sohbetin son mesajları, şikâyet edilen kişinin ülkesi ve iki kişinin karıştırılmış tanımlayıcıları. ${days} gün saklanır, sonra silinir.</li>
  <li><strong>Kart</strong>: seçtiğiniz takma ad ve ilgi alanları. Ülkenizle birlikte, size önerilen ve sohbet ettiğiniz kişilere gösterilir. Bunlar cihazınızda kalır; sunucu bunları yalnızca bağlı olduğunuz sürece bellekte tutar. Şikâyet edilen kişinin takma adı şikâyetle birlikte saklanır.</li>
  <li><strong>Ülke</strong>: IP adresinden belirlenir ve konuştuğun kişilere gösterilir. IP adresinin kendisi asla gösterilmez ve yalnızca karıştırılmış biçimde, bellekte, yasaklamaları uygulamak için tutulur.</li>
  <li><strong>Cihaz tanımlayıcısı</strong>: uygulama yüklendiğinde oluşturulan, karıştırılmış biçimde saklanan ve yalnızca engellemeleri ve yasaklamaları uygulamak için kullanılan rastgele bir tanımlayıcı. Bir reklam tanımlayıcısı değildir ve adınla ya da herhangi bir hesapla ilişkilendirilmez.</li>
  <li><strong>Bildirimler</strong>: izin verirsen, Apple’ın bildirimler için cihazına verdiği adres oturumun boyunca bellekte tutulur. Bir sohbet sırasında uygulamadan çıktığında yerin birkaç dakika korunur ve aldığın mesajlar, metinleri dahil, Apple’ın hizmeti üzerinden sana bildirim olarak gönderilir.</li>
  <li>Hesap yok, ad yok, kişi listesi yok, sohbet geçmişi yok, reklam yok, izleyici yok, analiz aracı yok.</li>
</ul>

<h2>Bunları kim alır</h2>
<ul>
  <li>Sohbetindeki kişiler mesajlarını alır ve ülkeni görür.</li>
  <li>Bildirimleri Apple iletir.</li>
  <li>Barındırma sağlayıcımız sunucuyu çalıştırır; ülkenin dışında bulunuyor olabilir.</li>
  <li>Hiçbir şey satmayız ve reklamverenlerle hiçbir şey paylaşmayız. Yasanın gerektirdiği durumlarda bilgileri yetkili makamlara iletebiliriz.</li>
</ul>

${letters}

<h2>Somewho Plus</h2>
<p>Somewho Plus, iPhone uygulamasında satılan ücretli seçeneklerden oluşur: otomatik yenilenen aylık bir abonelik ya da bir kez ödenen 24 saatlik bir geçiş. Fiyat, satın almadan önce uygulamada gösterilir. Uygulamadaki diğer her şey ücretsiz kalır.</p>
<p>Ödeme Apple hesabın üzerinden yapılır; ödeme bilgilerini asla görmeyiz. Abonelik, sen iptal edene kadar aynı fiyatla yenilenir; iptali dönemin bitiminden en az 24 saat önce, Apple hesabının ayarlarından yapman gerekir. Geçiş yenilenmez. Para iadeleri Apple’dan talep edilir.</p>
<p>Seçenekleri etkinleştirmek için uygulama, Apple’ın düzenlediği satın alma kanıtını sunucumuza gönderir (ürünü ve tarihlerini belirten, adını ve ödeme bilgilerini içermeyen imzalı bir makbuz). Sunucu bunu doğrular ve saklamaz.</p>
<p>Satın alımlar Apple’ın standart lisans sözleşmesi kapsamındadır: <a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/">Kullanım Koşulları (EULA)</a>. Kullanım kuralları, seçeneklerle de seçenekler olmadan da aynı şekilde geçerlidir.</p>
<h2>Hakların</h2>
<p>Cihazın hakkında elimizde ne olduğunu sorabilir ve bunun silinmesini isteyebilirsin; bunun için şuraya yaz: ${contact}. Hesap olmadığı için, ilgili sohbetin tarihini ve yaklaşık saatini bize söyle. Uygulamayı silmek, tanımlayıcıyı cihazından kaldırır.</p>

<h2>İletişim</h2>
<p>Verilerinle ilgili sorular, şikâyetler veya talepler: ${contact}.</p>`,
  support: ({ contact, legalHref, letters }) => `<h1>Yardım ve iletişim</h1>
<h2>Bize ulaş</h2>
<p>Bize yaz: ${contact}. Kötüye kullanım şikâyetlerini 24 saat içinde yanıtlarız.</p>

<h2>Biri kötü davranıyor</h2>
<p>Sohbette, sağ üstteki <strong>Şikâyet et</strong> düğmesine dokun, bir neden seç (ve grupta, kişiyi), sonra onayla. Sohbetten hemen ayrılırsın ve o kişiyle bir daha eşleştirilmezsin. Son mesajlar moderasyona gönderilir.</p>

<h2>Uygulamadan çıktım: sohbetim kayboldu mu?</h2>
<p>Hayır. Yerin 10 dakika korunur. iPhone’da, bildirimlere izin verilmişse, her mesaj sana bildirim olarak ulaşır; uygulamayı yeniden aç, sohbet kaçırdıklarınla birlikte orada.</p>

<h2>Bildirim almıyorum</h2>
<p>iPhone’unun Ayarlar’ında Somewho için bildirimlere izin verildiğini kontrol et. Bildirimler yalnızca bir sohbet sürerken ya da sen bir sohbet beklerken gönderilir.</p>

<h2>Erişimim askıya alındı</h2>
<p>Kısa süre içinde birkaç farklı kişi seni bildirdi. Askıya alma, uygulamada gösterilen saatte kendiliğinden kalkar. Bunun bir hata olduğunu düşünüyorsan bize yaz.</p>

<h2>Hakkımda neleri saklıyorsunuz?</h2>
<p>Hesap yok, ad yok, geçmiş yok. Ayrıntılar <a href="${legalHref}">kurallar ve gizlilik</a> sayfasında.</p>

${letters}`,
};
