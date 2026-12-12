/** Indonesian. Follows en.js sentence for sentence. */
export default {
  /** The language's own name, shown in the list of languages at the foot of the page. */
  name: "Bahasa Indonesia",
  nav: { legal: "Aturan dan privasi", support: "Bantuan dan kontak" },
  /** Stands in for the contact address when the server has none configured. */
  contactFallback: "alamat yang tertera di halaman App Store aplikasi ini",
  legalTitle: "aturan dan privasi",
  supportTitle: "bantuan dan kontak",
  legal: ({ contact, days, letters }) => `<h1>Aturan dan privasi</h1>
<p class="updated">Terakhir diperbarui: Desember 2026</p>

<h2>Aturan penggunaan</h2>
<ul>
  <li>Somewho ditujukan bagi orang berusia 18 tahun ke atas.</li>
  <li>Sebelum setiap obrolan, Anda melihat kartu orang lain (nama panggilan, negara, minat) lalu menyetujui atau melewati. Obrolan baru dibuka jika semua setuju.</li>
  <li>Tidak ada toleransi terhadap pelecehan, ancaman, ujaran kebencian, konten seksual yang tidak diminta, spam, atau penipuan.</li>
  <li>Konten apa pun yang menyeksualisasi anak di bawah umur berujung pada larangan penggunaan dan dapat dilaporkan kepada pihak berwenang.</li>
  <li>Jangan bagikan informasi pribadi (nama lengkap, alamat, data perbankan, kata sandi), baik milik Anda maupun milik orang lain.</li>
  <li>Anda dapat melaporkan siapa pun yang sedang berbicara dengan Anda, kapan saja, dari obrolan. Anda keluar dari obrolan tersebut dan tidak dipasangkan lagi dengan orang itu. Laporan ditinjau dalam waktu 24 jam; beberapa laporan berujung pada larangan penggunaan sementara, dan pelanggaran berat pada pengeluaran dari layanan.</li>
  <li><strong>Blokir</strong>. Blokir saja: Anda tidak akan pernah dipertemukan lagi dengan orang ini dan pesannya hilang dari layar Anda. Tidak ada yang dikirim ke moderasi.</li>
  <li>Dengan menggunakan Somewho, Anda menerima aturan ini. Kami dapat menangguhkan akses siapa pun yang melanggarnya.</li>
</ul>

<h2>Apa yang kami proses</h2>
<ul>
  <li><strong>Pesan</strong>: diteruskan oleh server kepada orang lain dalam obrolan, tanpa disimpan. Sebanyak 40 pesan terakhir dari sebuah obrolan ditahan dalam memori selama obrolan berlangsung, agar aplikasi yang kembali dapat mengejar ketertinggalannya. Pesan tersebut ditulis ke disk hanya jika seseorang dalam obrolan melaporkan obrolan itu, agar laporan tersebut dapat ditinjau.</li>
  <li><strong>Pesan suara</strong>: opsional, dan hanya dipertukarkan antara orang yang sama-sama mengaktifkannya. Pesan suara berdurasi paling lama 30 detik. Server menyimpannya di memori selama obrolan berlangsung, agar bisa didengarkan, lalu menghapusnya. Pesan itu hanya ditulis ke disk jika seseorang dalam obrolan melaporkannya, agar laporan dapat ditinjau, dan dihapus bersama laporan tersebut. Aplikasi hanya memakai mikrofon saat Anda merekam.</li>
  <li><strong>Laporan</strong>: alasan, pesan-pesan terakhir dalam obrolan, negara orang yang dilaporkan, dan pengenal tersamar dari kedua orang tersebut. Disimpan selama ${days} hari, lalu dihapus.</li>
  <li><strong>Kartu</strong>: nama panggilan dan minat yang Anda pilih. Bersama negara Anda, keduanya ditampilkan kepada orang yang ditawari mengobrol dengan Anda dan yang mengobrol dengan Anda. Keduanya disimpan di perangkat Anda; server hanya menyimpannya di memori selama Anda terhubung. Nama panggilan orang yang dilaporkan disimpan bersama laporannya.</li>
  <li><strong>Negara</strong>: ditentukan dari alamat IP Anda dan ditampilkan kepada orang yang berbicara dengan Anda. Alamat IP itu sendiri tidak pernah ditampilkan, dan hanya disimpan dalam bentuk tersamar, dalam memori, untuk menerapkan larangan penggunaan.</li>
  <li><strong>Pengenal perangkat</strong>: pengenal acak yang dibuat saat aplikasi diinstal, disimpan dalam bentuk tersamar, dan hanya digunakan untuk menerapkan pemblokiran dan larangan penggunaan. Pengenal ini bukan pengenal iklan dan tidak dikaitkan dengan nama Anda atau dengan akun apa pun.</li>
  <li><strong>Pemberitahuan</strong>: jika Anda mengizinkannya, alamat yang diberikan Apple kepada perangkat Anda untuk pemberitahuan ditahan dalam memori selama sesi Anda berlangsung. Saat Anda meninggalkan aplikasi di tengah obrolan, tempat Anda dipertahankan selama beberapa menit dan pesan yang Anda terima dikirimkan kepada Anda sebagai pemberitahuan melalui layanan Apple, termasuk teksnya.</li>
  <li>Tanpa akun, tanpa nama, tanpa daftar kontak, tanpa riwayat obrolan, tanpa iklan, tanpa pelacak, tanpa alat analitik.</li>
</ul>

<h2>Siapa yang menerimanya</h2>
<ul>
  <li>Orang-orang dalam obrolan Anda menerima pesan Anda dan melihat negara Anda.</li>
  <li>Apple menyampaikan pemberitahuan.</li>
  <li>Penyedia hosting kami menjalankan server; lokasinya mungkin berada di luar negara Anda.</li>
  <li>Kami tidak menjual apa pun dan tidak membagikan apa pun kepada pengiklan. Kami dapat meneruskan informasi kepada pihak berwenang apabila diwajibkan oleh hukum.</li>
</ul>

${letters}

<h2>Somewho Plus</h2>
<p>Somewho Plus adalah sekumpulan opsi berbayar yang dijual di aplikasi iPhone: langganan bulanan yang diperpanjang secara otomatis, atau pass 24 jam yang dibayar satu kali. Harganya ditampilkan di aplikasi sebelum Anda membeli. Semua hal lain di aplikasi tetap gratis.</p>
<p>Pembayaran dilakukan melalui akun Apple Anda; kami tidak pernah melihat data pembayaran Anda. Langganan diperpanjang dengan harga yang sama sampai Anda membatalkannya, setidaknya 24 jam sebelum periode berakhir, di pengaturan akun Apple Anda. Pass tidak diperpanjang. Pengembalian dana diminta kepada Apple.</p>
<p>Untuk mengaktifkan opsi tersebut, aplikasi mengirimkan kepada server kami bukti pembelian yang diterbitkan Apple (tanda terima bertanda tangan yang menyebutkan produk dan tanggal-tanggalnya, tanpa nama atau data pembayaran Anda). Server memeriksanya dan tidak menyimpannya.</p>
<p>Pembelian tunduk pada perjanjian lisensi standar Apple: <a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/">Ketentuan Penggunaan (EULA)</a>. Aturan penggunaan berlaku dengan cara yang sama, dengan atau tanpa opsi tersebut.</p>
<h2>Hak Anda</h2>
<p>Anda dapat menanyakan apa yang kami miliki tentang perangkat Anda, dan meminta agar data itu dihapus, dengan menulis ke ${contact}. Karena tidak ada akun, beri tahu kami tanggal dan perkiraan waktu obrolan yang dimaksud. Menghapus aplikasi akan menghapus pengenal tersebut dari perangkat Anda.</p>

<h2>Kontak</h2>
<p>Pertanyaan, laporan, atau permintaan terkait data Anda: ${contact}.</p>`,
  support: ({ contact, legalHref, letters }) => `<h1>Bantuan dan kontak</h1>
<h2>Hubungi kami</h2>
<p>Tulis ke ${contact}. Kami menjawab laporan penyalahgunaan dalam waktu 24 jam.</p>

<h2>Seseorang berperilaku buruk</h2>
<p>Di dalam obrolan, ketuk <strong>Laporkan</strong> di kanan atas, pilih alasan (dan, dalam grup, orangnya), lalu konfirmasikan. Anda langsung keluar dari obrolan dan tidak dipasangkan lagi dengan orang itu. Pesan-pesan terakhir dikirim ke moderasi.</p>

<h2>Saya keluar dari aplikasi: apakah obrolan saya hilang?</h2>
<p>Tidak. Tempat Anda dipertahankan selama 10 menit. Di iPhone, jika pemberitahuan diizinkan, setiap pesan sampai kepada Anda sebagai pemberitahuan; buka kembali aplikasi dan obrolan itu ada di sana beserta apa yang Anda lewatkan.</p>

<h2>Saya tidak menerima pemberitahuan</h2>
<p>Periksa apakah pemberitahuan diizinkan untuk Somewho di Pengaturan iPhone Anda. Pemberitahuan hanya dikirim selama obrolan sedang berlangsung, atau selama Anda menunggu obrolan.</p>

<h2>Akses saya ditangguhkan</h2>
<p>Beberapa orang yang berbeda melaporkan Anda dalam waktu singkat. Penangguhan berakhir dengan sendirinya pada waktu yang ditampilkan di aplikasi. Jika menurut Anda ini sebuah kekeliruan, tulis kepada kami.</p>

<h2>Apa yang Anda simpan tentang saya?</h2>
<p>Tanpa akun, tanpa nama, tanpa riwayat. Rinciannya ada di halaman <a href="${legalHref}">aturan dan privasi</a>.</p>

${letters}`,
};
