import { APP_NAME } from '../brand';
import type { Strings } from './fr';

export const id: Strings = {
  welcomeTitle: 'Tulis surat untuk\norang asing.',
  welcomeText: 'Satu surat, satu orang di suatu tempat di dunia, satu balasan. Tanpa nama, tanpa akun.',
  welcomeCta: 'Mulai',

  rulesTitle: 'Sebelum menulis',
  rules: [
    `${APP_NAME} hanya untuk usia 18 tahun ke atas.`,
    'Dilarang melecehkan, menyebar ujaran kebencian, mengirim konten seksual, spam, atau penipuan.',
    'Jangan cantumkan tautan, alamat, nomor, atau nama pengguna: surat bukan sarana untuk bertemu di tempat lain.',
    'Kamu bisa melaporkan surat atau balasan apa pun yang kamu terima. Laporan berulang berujung pada pemblokiran.',
    'Suratmu dibaca oleh satu orang saja, yang hanya melihat negaramu.',
  ],
  accept: 'Saya berusia 18 tahun atau lebih dan menyetujui aturan ini',
  continue: 'Lanjut',
  readMore: 'Baca selengkapnya',

  tagline: 'Tulis surat untuk orang asing.',
  pitch: 'Suratmu dikirim ke satu orang saja, di suatu tempat di dunia. Sebagai gantinya, surat berikutnya datang kepadamu.',
  write: 'Tulis surat',
  onItsWay: 'Sepucuk surat sedang menuju kepadamu',
  onItsWayMany: (n: number) => `${n} surat sedang menuju kepadamu`,
  onItsWayHint: 'Surat itu tiba begitu ada orang lain yang menulis. Kamu boleh keluar dari aplikasi.',
  delivered: (n: string) => `${n} surat telah sampai di seluruh dunia`,
  tabReceived: 'Diterima',
  tabSent: 'Terkirim',
  emptyReceived: 'Tulis sepucuk surat: surat berikutnya yang tiba akan jadi milikmu.',
  emptySent: 'Kamu belum mengirim apa pun.',
  isNew: 'Baru',
  fromTeam: `Tim ${APP_NAME}`,
  unknownPlace: '🏳️ Entah di mana',
  stateWaiting: 'Di jalan',
  stateDelivered: 'Tiba',
  stateOpened: 'Dibaca',
  stateReplied: 'Balasan',

  writeTitle: 'Suratmu',
  placeholder: 'Ceritakan sesuatu yang nyata: harimu, sebuah kenangan, sebuah pertanyaan…',
  writeHint: 'Hanya satu orang yang akan membacanya. Ia hanya akan melihat negaramu.',
  idea: 'Butuh ide?',
  ideas: [
    'Hal indah apa yang kamu lihat minggu ini?',
    'Nasihat apa yang akan kamu berikan kepada dirimu saat berusia 15 tahun?',
    'Gambarkan tempat yang membuatmu merasa di rumah.',
    'Apa yang belum pernah kamu ceritakan kepada siapa pun?',
    'Hal kecil apa yang membuatmu tersenyum hari ini?',
  ],
  send: 'Kirim',
  charsLeft: (n: number) => `${n} karakter lagi`,
  cancel: 'Batal',
  sentToast: 'Suratmu sudah berangkat.',

  back: 'Kembali',
  receivedTitle: 'Surat masuk',
  sentTitle: 'Suratmu',
  replyPlaceholder: 'Balasanmu…',
  replyHint: 'Kamu hanya bisa membalas sekali. Setelah itu, surat ini ditutup.',
  sendReply: 'Balas',
  yourReply: 'Balasanmu',
  theirReply: 'Balasannya',
  waitingHint: 'Suratmu sedang menunggu pembacanya. Surat itu berangkat begitu ada yang menulis.',
  deliveredHint: 'Suratmu sudah tiba. Belum dibuka.',
  openedHint: 'Suratmu sudah dibaca. Belum ada balasan.',
  report: 'Laporkan',
  remove: 'Hapus dari kotak suratku',
  withdraw: 'Tarik kembali suratku',
  confirm: 'Yakin?',

  reportTitle: 'Laporkan surat ini',
  reportTitleReply: 'Laporkan balasan ini',
  reportText: 'Surat ini hilang dari kotak suratmu dan kalian tidak akan pernah berkirim surat lagi. Apa yang tertulis dikirim ke moderasi.',
  reasons: {
    harassment: 'Pelecehan atau ujaran kebencian',
    sexual: 'Konten seksual',
    spam: 'Spam, penipuan, atau data kontak',
    minor: 'Anak di bawah umur atau situasi berbahaya',
    distress: 'Orang ini tampaknya dalam bahaya',
    other: 'Lainnya',
  },
  reportConfirm: 'Laporkan',
  reportedToast: 'Laporan terkirim. Terima kasih.',
  reportedLetterToast: 'Laporan terkirim. Surat lain sedang menuju kepadamu.',
  removedToast: 'Dihapus dari kotak suratmu.',

  errors: {
    short: (n: number) => `Surat minimal ${n} karakter.`,
    long: 'Teks ini terlalu panjang.',
    link: 'Tautan tidak diizinkan.',
    contact: 'Jangan cantumkan data kontak atau nama aplikasi lain: surat bukan sarana untuk bertemu di tempat lain.',
    term: 'Teks ini melanggar aturan. Coba tulis ulang.',
    rate: 'Kamu sudah banyak menulis hari ini. Kembalilah besok.',
    waiting: 'Surat-suratmu sebelumnya masih menunggu pembaca.',
    banned: (when: string) => `Aksesmu ditangguhkan sampai ${when} karena laporan.`,
    gone: 'Surat ini sudah tidak tersedia.',
    replied: 'Kamu sudah membalas surat ini.',
    offline: 'Tidak dapat terhubung ke server.',
  },
  retry: 'Coba lagi',

  careTitle: 'Kamu tidak sendirian',
  careText:
    'Suratmu tidak terkirim: orang asing belum tentu tahu cara menjawabmu. Ada orang-orang terlatih yang bisa mendengarkanmu sekarang juga, gratis dan tanpa menghakimi.',
  careCta: 'Cari saluran bantuan',
  careEmergency: 'Dalam keadaan darurat, hubungi nomor darurat di tempatmu.',
  careBack: 'Kembali ke suratku',

  menuRules: 'Aturan dan privasi',
  menuHelp: 'Bantuan dan kontak',
  menuErase: 'Hapus surat-suratku',
  eraseText:
    'Semua surat dan balasan yang kamu tulis akan dihapus, dari kotak suratmu maupun dari kotak surat orang-orang yang menerimanya. Tindakan ini tidak bisa dibatalkan.',
  eraseConfirm: 'Hapus semuanya',
  erasedToast: 'Surat-suratmu sudah dihapus.',
  close: 'Tutup',

  welcomeLetter: `Selamat datang.

Di sini, orang-orang saling berkirim surat tanpa saling mengenal. Tulis sepucuk surat: surat itu akan disampaikan kepada satu orang saja, di suatu tempat di dunia. Sebagai gantinya, kamu akan menerima surat berikutnya yang ditulis orang lain.

Satu surat, satu balasan, tidak lebih. Tak seorang pun melihat apa pun tentangmu selain negaramu.

Tulislah seperti kamu ingin disurati.`,
};
