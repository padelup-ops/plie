"""Les traductions de Peekaclaw.

Le français et l'anglais sont écrits dans le code (`T("…", "…")`). Les autres langues sont ici, rangées par phrase
anglaise ; ce script écrit `Pince/Strings.json` (lu par `Lang`) et les `InfoPlist.strings` de chaque langue, puis
vérifie que chaque phrase du code a bien sa traduction partout.

python3 pince/tools/strings.py
"""
import glob, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.join(HERE, "..", "Pince")
LANGS = ["es", "de", "it", "pt", "ja", "ko", "zh-Hans", "zh-Hant", "ru", "ar", "hi", "id", "tr"]

# phrase anglaise : es, de, it, pt, ja, ko, zh-Hans, zh-Hant, ru, ar, hi, id, tr
ROWS = {
    "Daily gift": ["Regalo del día", "Tagesgeschenk", "Regalo del giorno", "Presente do dia", "今日のプレゼント", "오늘의 선물", "每日礼物", "每日禮物", "Подарок дня", "هدية اليوم", "आज का तोहफ़ा", "Hadiah harian", "Günün hediyesi"],
    "Peekaclaw Pass": ["Pase Peekaclaw", "Peekaclaw-Pass", "Pass Peekaclaw", "Passe Peekaclaw", "Peekaclawパス", "Peekaclaw 패스", "Peekaclaw 通行证", "Peekaclaw 通行證", "Пропуск Peekaclaw", "بطاقة Peekaclaw", "Peekaclaw पास", "Pass Peekaclaw", "Peekaclaw Pass"],
    "Drop the claw": ["Bajar la pinza", "Greifer absenken", "Abbassa la pinza", "Descer a garra", "アームを下ろす", "집게 내리기", "放下爪子", "放下爪子", "Опустить клешню", "أنزل المخلب", "पंजा नीचे करें", "Turunkan capit", "Kıskacı indir"],
    "Insert a coin": ["Meter una moneda", "Münze einwerfen", "Inserisci una moneta", "Inserir uma moeda", "コインを入れる", "동전 넣기", "投币", "投幣", "Вставить монету", "أدخل عملة", "सिक्का डालें", "Masukkan koin", "Jeton at"],
    "%@ tries left": ["Quedan %@ intentos", "Noch %@ Versuche", "%@ tentativi rimasti", "Restam %@ tentativas", "残り%@回", "%@번 남음", "还剩 %@ 次", "還剩 %@ 次", "Осталось попыток: %@", "المحاولات المتبقية: %@", "%@ कोशिशें बाकी", "Sisa %@ percobaan", "%@ deneme kaldı"],
    "Plushies": ["Peluches", "Plüschis", "Peluche", "Pelúcias", "ぬいぐるみ", "인형", "玩偶", "玩偶", "Игрушки", "الدمى", "खिलौने", "Boneka", "Peluşlar"],
    "Recenter": ["Centrar", "Zentrieren", "Centra", "Centrar", "中央に戻す", "가운데로", "回正", "回正", "Центр", "توسيط", "बीच में", "Tengahkan", "Ortala"],
    "Sound": ["Sonido", "Ton", "Audio", "Som", "サウンド", "소리", "声音", "聲音", "Звук", "الصوت", "आवाज़", "Suara", "Ses"],
    "Settings": ["Ajustes", "Optionen", "Opzioni", "Ajustes", "設定", "설정", "设置", "設定", "Настройки", "الإعدادات", "सेटिंग", "Setelan", "Ayarlar"],
    "I caught %@ in Peekaclaw!": ["¡He atrapado a %@ en Peekaclaw!", "Ich habe %@ in Peekaclaw geschnappt!", "Ho preso %@ in Peekaclaw!", "Peguei %@ no Peekaclaw!", "Peekaclawで%@をゲット！", "Peekaclaw에서 %@ 뽑았어요!", "我在 Peekaclaw 抓到了%@！", "我在 Peekaclaw 抓到了%@！", "Я поймал(а) %@ в Peekaclaw!", "أمسكتُ %@ في Peekaclaw!", "मैंने Peekaclaw में %@ को पकड़ा!", "Aku dapat %@ di Peekaclaw!", "Peekaclaw'da %@ yakaladım!"],
    "Share": ["Compartir", "Teilen", "Condividi", "Compartilhar", "シェア", "공유", "分享", "分享", "Поделиться", "مشاركة", "शेयर करें", "Bagikan", "Paylaş"],
    "Share %@": ["Compartir %@", "%@ teilen", "Condividi %@", "Compartilhar %@", "%@をシェア", "%@ 공유", "分享%@", "分享%@", "Поделиться: %@", "مشاركة %@", "%@ शेयर करें", "Bagikan %@", "%@ paylaş"],
    "You got one!": ["¡Lo tienes!", "Geschafft!", "Preso!", "Você pegou!", "ゲット！", "뽑았다!", "抓到了！", "抓到了！", "Поймали!", "أمسكتَها!", "मिल गया!", "Dapat!", "Yakaladın!"],
    "NEW": ["NUEVO", "NEU", "NUOVO", "NOVO", "NEW", "NEW", "新", "新", "НОВЫЙ", "جديد", "नया", "BARU", "YENİ"],
    "Yay!": ["¡Genial!", "Juhu!", "Evviva!", "Oba!", "やった！", "야호!", "太棒了！", "太棒了！", "Ура!", "رائع!", "वाह!", "Hore!", "Yaşasın!"],
    "My plushies": ["Mis peluches", "Meine Plüschis", "I miei peluche", "Minhas pelúcias", "ぬいぐるみ図鑑", "내 인형", "我的玩偶", "我的玩偶", "Мои игрушки", "دُماي", "मेरे खिलौने", "Bonekaku", "Peluşlarım"],
    "Close": ["Cerrar", "Schließen", "Chiudi", "Fechar", "閉じる", "닫기", "关闭", "關閉", "Закрыть", "إغلاق", "बंद करें", "Tutup", "Kapat"],
    "Owned": ["Comprado", "Gekauft", "Acquistato", "Adquirido", "購入済み", "보유 중", "已拥有", "已擁有", "Куплено", "تم الشراء", "खरीदा हुआ", "Dimiliki", "Alındı"],
    "Sound effects": ["Efectos de sonido", "Soundeffekte", "Effetti sonori", "Efeitos sonoros", "効果音", "효과음", "音效", "音效", "Звуковые эффекты", "المؤثرات الصوتية", "ध्वनि प्रभाव", "Efek suara", "Ses efektleri"],
    "Music": ["Música", "Musik", "Musica", "Música", "音楽", "음악", "音乐", "音樂", "Музыка", "الموسيقى", "संगीत", "Musik", "Müzik"],
    "Easy mode": ["Modo fácil", "Leichter Modus", "Modalità facile", "Modo fácil", "かんたんモード", "쉬운 모드", "简单模式", "簡單模式", "Лёгкий режим", "الوضع السهل", "आसान मोड", "Mode mudah", "Kolay mod"],
    "Vibrations": ["Vibraciones", "Vibrationen", "Vibrazioni", "Vibrações", "振動", "진동", "振动", "震動", "Вибрация", "الاهتزازات", "कंपन", "Getaran", "Titreşimler"],
    "3D effect": ["Efecto 3D", "3D-Effekt", "Effetto 3D", "Efeito 3D", "3D効果", "3D 효과", "3D 效果", "3D 效果", "3D-эффект", "تأثير ثلاثي الأبعاد", "3D प्रभाव", "Efek 3D", "3D efekti"],
    "Off": ["Plano", "Flach", "Piatto", "Plano", "オフ", "끔", "关", "關", "Выкл.", "إيقاف", "बंद", "Mati", "Kapalı"],
    "Normal": ["Normal", "Normal", "Normale", "Normal", "ふつう", "보통", "标准", "標準", "Обычный", "عادي", "सामान्य", "Normal", "Normal"],
    "Strong": ["Fuerte", "Stark", "Forte", "Forte", "つよい", "강하게", "强", "強", "Сильный", "قوي", "तेज़", "Kuat", "Güçlü"],
    "Tracking": ["Seguimiento", "Tracking", "Tracciamento", "Rastreamento", "トラッキング", "추적", "追踪", "追蹤", "Отслеживание", "التتبع", "ट्रैकिंग", "Pelacakan", "Takip"],
    "Automatic tracking": ["Seguimiento automático", "Automatisches Tracking", "Tracciamento automatico", "Rastreamento automático", "自動トラッキング", "자동 추적", "自动追踪", "自動追蹤", "Автоматическое отслеживание", "تتبع تلقائي", "स्वचालित ट्रैकिंग", "Pelacakan otomatis", "Otomatik takip"],
    "Plain camera": ["Cámara simple", "Einfache Kamera", "Fotocamera semplice", "Câmera simples", "通常カメラ", "일반 카메라", "普通相机", "一般相機", "Обычная камера", "كاميرا عادية", "साधारण कैमरा", "Kamera biasa", "Düz kamera"],
    "Tune the 3D effect for this screen": ["Ajustar el efecto 3D para esta pantalla", "3D-Effekt für diesen Bildschirm einstellen", "Regola l'effetto 3D per questo schermo", "Ajustar o efeito 3D para esta tela", "この画面の3D効果を調整", "이 화면에 맞게 3D 효과 조정", "为此屏幕调整 3D 效果", "為此螢幕調整 3D 效果", "Настроить 3D-эффект для этого экрана", "اضبط التأثير الثلاثي الأبعاد لهذه الشاشة", "इस स्क्रीन के लिए 3D प्रभाव सेट करें", "Atur efek 3D untuk layar ini", "3D efektini bu ekrana göre ayarla"],
    "Recenter the view": ["Centrar la vista", "Ansicht zentrieren", "Centra la vista", "Centrar a vista", "視点を中央に戻す", "시점 가운데로", "视角回正", "視角回正", "Центрировать вид", "توسيط المنظر", "दृश्य बीच में लाएँ", "Tengahkan tampilan", "Görünümü ortala"],
    "The picture stays still.": ["La imagen se queda fija.", "Das Bild bleibt ruhig.", "L'immagine resta ferma.", "A imagem fica parada.", "画面は動きません。", "화면이 고정됩니다.", "画面保持不动。", "畫面保持不動。", "Картинка неподвижна.", "الصورة تبقى ثابتة.", "तस्वीर स्थिर रहती है।", "Gambar tetap diam.", "Görüntü sabit kalır."],
    " No image is recorded or sent.": [" No se graba ni se envía ninguna imagen.", " Es wird kein Bild gespeichert oder gesendet.", " Nessuna immagine viene registrata o inviata.", " Nenhuma imagem é gravada ou enviada.", " 映像は保存も送信もされません。", " 영상은 저장되거나 전송되지 않습니다.", " 不会录制或发送任何画面。", " 不會錄製或傳送任何畫面。", " Изображение не записывается и не отправляется.", " لا تُسجَّل أي صورة ولا تُرسَل.", " कोई तस्वीर रिकॉर्ड या भेजी नहीं जाती।", " Tidak ada gambar yang direkam atau dikirim.", " Hiçbir görüntü kaydedilmez ve gönderilmez."],
    "I can see your head.": ["Veo tu cabeza.", "Ich sehe deinen Kopf.", "Vedo la tua testa.", "Estou vendo sua cabeça.", "頭が見えています。", "머리가 보여요.", "看到你的头了。", "看到你的頭了。", "Я вижу вашу голову.", "أرى رأسك.", "मुझे आपका सिर दिख रहा है।", "Kepalamu terlihat.", "Başını görüyorum."],
    "I can't see your face: sit right in front of the front camera, in good light.": ["No veo tu cara: ponte justo delante de la cámara frontal, con buena luz.", "Ich sehe dein Gesicht nicht: Setz dich direkt vor die Frontkamera, bei gutem Licht.", "Non vedo il tuo viso: mettiti proprio davanti alla fotocamera frontale, con una buona luce.", "Não vejo seu rosto: fique bem em frente à câmera frontal, com boa luz.", "顔が見えません。明るい場所でフロントカメラの正面に座ってください。", "얼굴이 보이지 않아요. 밝은 곳에서 전면 카메라 바로 앞에 앉아 주세요.", "看不到你的脸：请在光线充足的地方正对前置摄像头。", "看不到你的臉：請在光線充足的地方正對前置相機。", "Не вижу лица: сядьте прямо перед фронтальной камерой при хорошем свете.", "لا أرى وجهك: اجلس أمام الكاميرا الأمامية مباشرة في إضاءة جيدة.", "आपका चेहरा नहीं दिख रहा: अच्छी रोशनी में फ्रंट कैमरे के ठीक सामने बैठें।", "Wajahmu tidak terlihat: duduklah tepat di depan kamera depan, di tempat terang.", "Yüzünü göremiyorum: iyi ışıkta ön kameranın tam karşısına geç."],
    "Without the camera, the effect follows the tilt of the device: lean it to look around.": ["Sin la cámara, el efecto sigue la inclinación del dispositivo: inclínalo para mirar alrededor.", "Ohne Kamera folgt der Effekt der Neigung des Geräts: Kippe es, um dich umzusehen.", "Senza la fotocamera, l'effetto segue l'inclinazione del dispositivo: inclinalo per guardarti intorno.", "Sem a câmera, o efeito segue a inclinação do aparelho: incline-o para olhar em volta.", "カメラなしの場合、端末の傾きに合わせて動きます。傾けて見回しましょう。", "카메라가 없으면 기기 기울기를 따라 움직여요. 기울여서 둘러보세요.", "不使用摄像头时，效果会跟随设备倾斜：倾斜设备即可环顾四周。", "不使用相機時，效果會跟隨裝置傾斜：傾斜裝置即可環顧四周。", "Без камеры эффект следует за наклоном устройства: наклоняйте его, чтобы осмотреться.", "بدون الكاميرا يتبع التأثير ميلان الجهاز: أمِله لتنظر حولك.", "कैमरे के बिना, प्रभाव डिवाइस के झुकाव के साथ चलता है: चारों ओर देखने के लिए उसे झुकाएँ।", "Tanpa kamera, efek mengikuti kemiringan perangkat: miringkan untuk melihat sekeliling.", "Kamera olmadan efekt cihazın eğimini izler: etrafa bakmak için cihazı eğ."],
    "The 3D effect isn't available on this device.": ["El efecto 3D no está disponible en este dispositivo.", "Der 3D-Effekt ist auf diesem Gerät nicht verfügbar.", "L'effetto 3D non è disponibile su questo dispositivo.", "O efeito 3D não está disponível neste aparelho.", "この端末では3D効果を利用できません。", "이 기기에서는 3D 효과를 사용할 수 없습니다.", "此设备不支持 3D 效果。", "此裝置不支援 3D 效果。", "3D-эффект недоступен на этом устройстве.", "التأثير الثلاثي الأبعاد غير متاح على هذا الجهاز.", "इस डिवाइस पर 3D प्रभाव उपलब्ध नहीं है।", "Efek 3D tidak tersedia di perangkat ini.", "3D efekti bu cihazda kullanılamıyor."],
    "A claw machine… in 3D": ["Una máquina de gancho… en 3D", "Ein Greifautomat … in 3D", "Una macchina pesca peluche… in 3D", "Uma máquina de garra… em 3D", "クレーンゲームが…3Dに", "인형뽑기… 3D로", "抓娃娃机……3D 的", "夾娃娃機……3D 的", "Автомат с игрушками… в 3D", "لعبة المخلب… بالأبعاد الثلاثية", "क्लॉ मशीन… 3D में", "Mesin capit… dalam 3D", "Oyuncak makinesi… 3D olarak"],
    "Move your head: see behind the glass": ["Mueve la cabeza: mira detrás del cristal", "Beweg den Kopf: Schau hinter das Glas", "Muovi la testa: guarda dietro il vetro", "Mexa a cabeça: veja atrás do vidro", "頭を動かすとガラスの奥が見える", "머리를 움직이면 유리 너머가 보여요", "动动头：看看玻璃后面", "動動頭：看看玻璃後面", "Двигайте головой: загляните за стекло", "حرّك رأسك: انظر خلف الزجاج", "सिर हिलाएँ: शीशे के पीछे देखें", "Gerakkan kepala: intip di balik kaca", "Başını oynat: camın arkasını gör"],
    "Aim true and grab it!": ["¡Apunta bien y atrápalo!", "Ziel genau und schnapp es dir!", "Mira bene e prendilo!", "Mire bem e pegue!", "よく狙ってゲット！", "잘 조준해서 뽑아요!", "瞄准，抓住它！", "瞄準，抓住它！", "Цельтесь точнее и хватайте!", "صوّب جيدًا وأمسك بها!", "सही निशाना लगाएँ और पकड़ें!", "Bidik tepat dan tangkap!", "İyi nişan al ve yakala!"],
    "Free coins come back tomorrow.": ["Las monedas gratis vuelven mañana.", "Gratis-Münzen gibt es morgen wieder.", "Le monete gratis tornano domani.", "As moedas grátis voltam amanhã.", "無料コインは明日また届きます。", "무료 동전은 내일 다시 받아요.", "免费金币明天再来。", "免費金幣明天再來。", "Бесплатные монеты вернутся завтра.", "العملات المجانية تعود غدًا.", "मुफ़्त सिक्के कल फिर मिलेंगे।", "Koin gratis datang lagi besok.", "Ücretsiz jetonlar yarın yeniden gelir."],
    "Unlimited coins, forever": ["Monedas ilimitadas, para siempre", "Unbegrenzt Münzen, für immer", "Monete illimitate, per sempre", "Moedas ilimitadas, para sempre", "コイン無制限、ずっと", "동전 무제한, 영원히", "无限金币，永久有效", "無限金幣，永久有效", "Безлимитные монеты, навсегда", "عملات بلا حدود، إلى الأبد", "असीमित सिक्के, हमेशा के लिए", "Koin tanpa batas, selamanya", "Sınırsız jeton, sonsuza dek"],
    "The golden claw": ["La pinza dorada", "Der goldene Greifer", "La pinza dorata", "A garra dourada", "ゴールドのアーム", "황금 집게", "黄金爪子", "黃金爪子", "Золотая клешня", "المخلب الذهبي", "सुनहरा पंजा", "Capit emas", "Altın kıskaç"],
    "One purchase, no subscription": ["Una sola compra, sin suscripción", "Einmal kaufen, kein Abo", "Un solo acquisto, nessun abbonamento", "Uma única compra, sem assinatura", "買い切り、サブスクなし", "한 번 구매, 구독 없음", "一次购买，无需订阅", "一次購買，無需訂閱", "Одна покупка, без подписки", "شراء واحد، بلا اشتراك", "एक बार खरीदें, कोई सब्सक्रिप्शन नहीं", "Sekali beli, tanpa langganan", "Tek satın alma, abonelik yok"],
    "Unlock": ["Desbloquear", "Freischalten", "Sblocca", "Desbloquear", "アンロック", "잠금 해제", "解锁", "解鎖", "Открыть", "فتح", "अनलॉक करें", "Buka", "Kilidi aç"],
    "Restore purchases": ["Restaurar compras", "Käufe wiederherstellen", "Ripristina acquisti", "Restaurar compras", "購入を復元", "구매 복원", "恢复购买", "回復購買", "Восстановить покупки", "استعادة المشتريات", "खरीदारी बहाल करें", "Pulihkan pembelian", "Satın alımları geri yükle"],
    "Later": ["Más tarde", "Später", "Più tardi", "Mais tarde", "あとで", "나중에", "以后再说", "稍後再說", "Позже", "لاحقًا", "बाद में", "Nanti", "Sonra"],
    "Tune the 3D effect": ["Ajustar el efecto 3D", "3D-Effekt einstellen", "Regola l'effetto 3D", "Ajustar o efeito 3D", "3D効果を調整", "3D 효과 조정", "调整 3D 效果", "調整 3D 效果", "Настроить 3D-эффект", "ضبط التأثير الثلاثي الأبعاد", "3D प्रभाव सेट करें", "Atur efek 3D", "3D efektini ayarla"],
    "Cancel": ["Cancelar", "Abbrechen", "Annulla", "Cancelar", "キャンセル", "취소", "取消", "取消", "Отмена", "إلغاء", "रद्द करें", "Batal", "Vazgeç"],
    "Next": ["Siguiente", "Weiter", "Avanti", "Avançar", "次へ", "다음", "下一步", "下一步", "Далее", "التالي", "आगे", "Lanjut", "İleri"],
    "Done": ["Listo", "Fertig", "Fine", "Concluir", "完了", "완료", "完成", "完成", "Готово", "تم", "हो गया", "Selesai", "Bitti"],
    "Sit as you would to play, your head right in front of the screen. Then tap Next.": ["Ponte como para jugar, con la cabeza justo delante de la pantalla. Luego toca Siguiente.", "Setz dich wie zum Spielen hin, den Kopf direkt vor dem Bildschirm. Tippe dann auf Weiter.", "Mettiti come per giocare, con la testa proprio davanti allo schermo. Poi tocca Avanti.", "Fique como se fosse jogar, com a cabeça bem em frente à tela. Depois toque em Avançar.", "遊ぶときの姿勢で、頭を画面の正面に置いてください。そのあと「次へ」をタップ。", "게임할 때처럼 앉아 머리를 화면 바로 앞에 두세요. 그런 다음 '다음'을 누르세요.", "像平时玩游戏一样坐好，头正对屏幕。然后点“下一步”。", "像平常玩遊戲一樣坐好，頭正對螢幕。然後點「下一步」。", "Сядьте как для игры, голова прямо перед экраном. Затем нажмите «Далее».", "اجلس كما تجلس للعب ورأسك أمام الشاشة مباشرة. ثم اضغط «التالي».", "जैसे खेलते समय बैठते हैं वैसे बैठें, सिर स्क्रीन के ठीक सामने। फिर «आगे» दबाएँ।", "Duduklah seperti saat bermain, kepala tepat di depan layar. Lalu ketuk Lanjut.", "Oynar gibi otur, başın ekranın tam karşısında olsun. Sonra İleri'ye dokun."],
    "Without moving the device, shift your head a hand's width to the RIGHT. Then tap Next.": ["Sin mover el dispositivo, desplaza la cabeza un palmo hacia la DERECHA. Luego toca Siguiente.", "Ohne das Gerät zu bewegen: Schieb den Kopf eine Handbreit nach RECHTS. Tippe dann auf Weiter.", "Senza muovere il dispositivo, sposta la testa di una mano verso DESTRA. Poi tocca Avanti.", "Sem mexer no aparelho, mova a cabeça um palmo para a DIREITA. Depois toque em Avançar.", "端末を動かさずに、頭を手のひら1つ分「右」へずらしてください。そのあと「次へ」をタップ。", "기기는 그대로 두고 머리를 손바닥 하나만큼 '오른쪽'으로 옮기세요. 그런 다음 '다음'을 누르세요.", "保持设备不动，把头向“右”移动一个手掌的宽度。然后点“下一步”。", "保持裝置不動，把頭向「右」移動一個手掌的寬度。然後點「下一步」。", "Не двигая устройство, сместите голову на ширину ладони ВПРАВО. Затем нажмите «Далее».", "دون تحريك الجهاز، حرّك رأسك بمقدار عرض كف نحو اليمين. ثم اضغط «التالي».", "डिवाइस हिलाए बिना, सिर को एक हथेली भर दाईं ओर खिसकाएँ। फिर «आगे» दबाएँ।", "Tanpa menggerakkan perangkat, geser kepala selebar telapak tangan ke KANAN. Lalu ketuk Lanjut.", "Cihazı oynatmadan başını bir el genişliği kadar SAĞA kaydır. Sonra İleri'ye dokun."],
    "Come back to the middle, then RAISE your head a hand's width (or lower the device). Then tap Done.": ["Vuelve al centro y SUBE la cabeza un palmo (o baja el dispositivo). Luego toca Listo.", "Komm zurück zur Mitte und HEBE den Kopf eine Handbreit (oder senke das Gerät). Tippe dann auf Fertig.", "Torna al centro, poi ALZA la testa di una mano (o abbassa il dispositivo). Poi tocca Fine.", "Volte para o meio e SUBA a cabeça um palmo (ou abaixe o aparelho). Depois toque em Concluir.", "中央に戻り、頭を手のひら1つ分「上」へ上げてください（または端末を下げる）。そのあと「完了」をタップ。", "가운데로 돌아와 머리를 손바닥 하나만큼 '위'로 올리세요(또는 기기를 내리세요). 그런 다음 '완료'를 누르세요.", "回到中间，再把头“抬高”一个手掌的宽度（或把设备放低）。然后点“完成”。", "回到中間，再把頭「抬高」一個手掌的寬度（或把裝置放低）。然後點「完成」。", "Вернитесь в центр, затем ПОДНИМИТЕ голову на ширину ладони (или опустите устройство). Затем нажмите «Готово».", "عُد إلى الوسط ثم ارفع رأسك بمقدار عرض كف (أو أنزل الجهاز). ثم اضغط «تم».", "बीच में लौटें, फिर सिर को एक हथेली भर ऊपर उठाएँ (या डिवाइस नीचे करें)। फिर «हो गया» दबाएँ।", "Kembali ke tengah, lalu NAIKKAN kepala selebar telapak tangan (atau turunkan perangkat). Lalu ketuk Selesai.", "Ortaya dön, sonra başını bir el genişliği kadar YUKARI kaldır (ya da cihazı indir). Sonra Bitti'ye dokun."],
    "The machine is in 3D: move your head to look around the sides and over the top.": ["La máquina está en 3D: mueve la cabeza para mirar por los lados y por encima.", "Der Automat ist in 3D: Beweg den Kopf, um seitlich und von oben hineinzuschauen.", "La macchina è in 3D: muovi la testa per guardare ai lati e dall'alto.", "A máquina é em 3D: mexa a cabeça para olhar pelos lados e por cima.", "マシンは3Dです。頭を動かして、横や上からのぞいてみましょう。", "기계가 3D예요. 머리를 움직여 옆과 위에서 들여다보세요.", "机器是 3D 的：动动头，从两侧和上方看看。", "機台是 3D 的：動動頭，從兩側和上方看看。", "Автомат объёмный: двигайте головой, чтобы заглянуть сбоку и сверху.", "الآلة ثلاثية الأبعاد: حرّك رأسك لتنظر من الجانبين ومن الأعلى.", "मशीन 3D में है: किनारों और ऊपर से देखने के लिए सिर हिलाएँ।", "Mesinnya 3D: gerakkan kepala untuk melihat dari samping dan dari atas.", "Makine 3D: yanlardan ve üstten bakmak için başını oynat."],
    "Slide a coin into the slot: it buys three tries. Put the claw right above a plushie, then drop it.": ["Desliza una moneda en la ranura: da tres intentos. Coloca la pinza justo encima de un peluche y suéltala.", "Schieb eine Münze in den Schlitz: Sie bringt drei Versuche. Bring den Greifer genau über ein Plüschi und lass ihn herunter.", "Fai scivolare una moneta nella fessura: vale tre tentativi. Porta la pinza proprio sopra un peluche, poi abbassala.", "Deslize uma moeda na fenda: ela dá três tentativas. Coloque a garra bem em cima de uma pelúcia e desça.", "コインを投入口にスライドすると3回遊べます。アームをぬいぐるみの真上に合わせて下ろしましょう。", "동전을 투입구에 밀어 넣으면 세 번 할 수 있어요. 집게를 인형 바로 위에 맞추고 내리세요.", "把金币滑进投币口：可以玩三次。把爪子移到玩偶正上方，然后放下。", "把金幣滑進投幣口：可以玩三次。把爪子移到玩偶正上方，然後放下。", "Вставьте монету в прорезь: она даёт три попытки. Наведите клешню точно на игрушку и опускайте.", "أدخل عملة في الفتحة: تمنحك ثلاث محاولات. ضع المخلب فوق دمية تمامًا ثم أنزله.", "सिक्का स्लॉट में सरकाएँ: तीन कोशिशें मिलती हैं। पंजे को खिलौने के ठीक ऊपर लाएँ, फिर नीचे करें।", "Geser koin ke slot: dapat tiga percobaan. Posisikan capit tepat di atas boneka, lalu turunkan.", "Jetonu yuvaya kaydır: üç deneme verir. Kıskacı bir peluşun tam üstüne getir, sonra indir."],
    "The front camera is only used to locate your head. No image is recorded or sent.": ["La cámara frontal solo sirve para localizar tu cabeza. No se graba ni se envía ninguna imagen.", "Die Frontkamera dient nur dazu, deinen Kopf zu orten. Es wird kein Bild gespeichert oder gesendet.", "La fotocamera frontale serve solo a individuare la tua testa. Nessuna immagine viene registrata o inviata.", "A câmera frontal só serve para localizar sua cabeça. Nenhuma imagem é gravada ou enviada.", "フロントカメラは頭の位置を知るためだけに使います。映像は保存も送信もされません。", "전면 카메라는 머리 위치를 찾는 데만 쓰입니다. 영상은 저장되거나 전송되지 않습니다.", "前置摄像头只用来定位你的头部。不会录制或发送任何画面。", "前置相機只用來定位你的頭部。不會錄製或傳送任何畫面。", "Фронтальная камера нужна только для определения положения головы. Изображение не записывается и не отправляется.", "تُستخدم الكاميرا الأمامية لتحديد موضع رأسك فقط. لا تُسجَّل أي صورة ولا تُرسَل.", "फ्रंट कैमरा सिर्फ़ आपके सिर की जगह जानने के लिए है। कोई तस्वीर रिकॉर्ड या भेजी नहीं जाती।", "Kamera depan hanya dipakai untuk mengetahui posisi kepalamu. Tidak ada gambar yang direkam atau dikirim.", "Ön kamera yalnızca başının yerini bulmak için kullanılır. Hiçbir görüntü kaydedilmez ve gönderilmez."],
    "Let's play!": ["¡A jugar!", "Los geht's!", "Giochiamo!", "Vamos jogar!", "あそぶ！", "시작!", "开始玩！", "開始玩！", "Играть!", "هيا نلعب!", "चलो खेलें!", "Ayo main!", "Hadi oynayalım!"],
    "I can't see your face. Sit in front of the screen, in good light.": ["No veo tu cara. Ponte delante de la pantalla, con buena luz.", "Ich sehe dein Gesicht nicht. Setz dich vor den Bildschirm, bei gutem Licht.", "Non vedo il tuo viso. Mettiti davanti allo schermo, con una buona luce.", "Não vejo seu rosto. Fique em frente à tela, com boa luz.", "顔が見えません。明るい場所で画面の正面に座ってください。", "얼굴이 보이지 않아요. 밝은 곳에서 화면 앞에 앉아 주세요.", "看不到你的脸。请在光线充足的地方正对屏幕。", "看不到你的臉。請在光線充足的地方正對螢幕。", "Не вижу лица. Сядьте перед экраном при хорошем свете.", "لا أرى وجهك. اجلس أمام الشاشة في إضاءة جيدة.", "आपका चेहरा नहीं दिख रहा। अच्छी रोशनी में स्क्रीन के सामने बैठें।", "Wajahmu tidak terlihat. Duduklah di depan layar, di tempat terang.", "Yüzünü göremiyorum. İyi ışıkta ekranın karşısına geç."],
    "Move a bit further to the right.": ["Muévete un poco más a la derecha.", "Rück noch etwas weiter nach rechts.", "Spostati ancora un po' a destra.", "Vá um pouco mais para a direita.", "もう少し右へ動いてください。", "오른쪽으로 조금 더 옮겨 주세요.", "再往右移一点。", "再往右移一點。", "Сдвиньтесь ещё немного вправо.", "تحرّك قليلًا أكثر نحو اليمين.", "थोड़ा और दाईं ओर जाएँ।", "Geser sedikit lagi ke kanan.", "Biraz daha sağa kay."],
    "I didn't see your head go up. Raise it a bit more, or lower the device.": ["No he visto subir tu cabeza. Súbela un poco más o baja el dispositivo.", "Ich habe nicht gesehen, dass dein Kopf hochgeht. Heb ihn etwas mehr oder senke das Gerät.", "Non ho visto la tua testa salire. Alzala ancora un po' o abbassa il dispositivo.", "Não vi sua cabeça subir. Suba um pouco mais ou abaixe o aparelho.", "頭が上がったのを確認できませんでした。もう少し上げるか、端末を下げてください。", "머리가 올라가는 것을 보지 못했어요. 조금 더 올리거나 기기를 내려 주세요.", "没看到你的头抬高。请再抬高一点，或把设备放低。", "沒看到你的頭抬高。請再抬高一點，或把裝置放低。", "Я не увидел, что голова поднялась. Поднимите её чуть выше или опустите устройство.", "لم أرَ رأسك يرتفع. ارفعه قليلًا أكثر أو أنزل الجهاز.", "सिर ऊपर जाता नहीं दिखा। थोड़ा और उठाएँ, या डिवाइस नीचे करें।", "Kepalamu tidak terlihat naik. Naikkan sedikit lagi, atau turunkan perangkat.", "Başının yükseldiğini görmedim. Biraz daha kaldır ya da cihazı indir."],
    "Common": ["Común", "Gewöhnlich", "Comune", "Comum", "コモン", "일반", "普通", "普通", "Обычный", "شائع", "आम", "Biasa", "Sıradan"],
    "Uncommon": ["Poco común", "Ungewöhnlich", "Non comune", "Incomum", "アンコモン", "고급", "少见", "少見", "Необычный", "غير شائع", "कम मिलने वाला", "Tidak biasa", "Nadir değil"],
    "Rare": ["Raro", "Selten", "Raro", "Raro", "レア", "희귀", "稀有", "稀有", "Редкий", "نادر", "दुर्लभ", "Langka", "Nadir"],
    "Legendary": ["Legendario", "Legendär", "Leggendario", "Lendário", "レジェンド", "전설", "传说", "傳說", "Легендарный", "أسطوري", "पौराणिक", "Legendaris", "Efsanevi"],
    "Lily the frog": ["Lily la rana", "Lily der Frosch", "Lily la rana", "Lily, a rã", "カエルのリリー", "개구리 릴리", "青蛙莉莉", "青蛙莉莉", "Лягушка Лили", "الضفدع ليلي", "लिली मेंढक", "Lily si katak", "Kurbağa Lily"],
    "Praline the bear": ["Praline el osito", "Praline der Bär", "Praline l'orsetto", "Praline, o ursinho", "クマのプラリネ", "곰 프랄린", "小熊果仁", "小熊果仁", "Мишка Пралине", "الدب برالين", "प्रालीन भालू", "Praline si beruang", "Ayı Praline"],
    "Mochi the bunny": ["Mochi el conejo", "Mochi der Hase", "Mochi il coniglio", "Mochi, o coelho", "ウサギのモチ", "토끼 모찌", "兔子麻糬", "兔子麻糬", "Зайка Моти", "الأرنب موتشي", "मोची खरगोश", "Mochi si kelinci", "Tavşan Mochi"],
    "Rusty the fox": ["Rusty el zorro", "Rusty der Fuchs", "Rusty la volpe", "Rusty, a raposa", "キツネのラスティ", "여우 러스티", "狐狸小锈", "狐狸小鏽", "Лис Расти", "الثعلب رَستي", "रस्टी लोमड़ी", "Rusty si rubah", "Tilki Rusty"],
    "Bubble the whale": ["Bubble la ballena", "Bubble der Wal", "Bubble la balena", "Bubble, a baleia", "クジラのバブル", "고래 버블", "鲸鱼泡泡", "鯨魚泡泡", "Кит Бабл", "الحوت بَبل", "बबल व्हेल", "Bubble si paus", "Balina Bubble"],
    "Cap the mushroom": ["Cap la seta", "Cap der Pilz", "Cap il fungo", "Cap, o cogumelo", "キノコのキャップ", "버섯 캡", "蘑菇小帽", "蘑菇小帽", "Грибок Кэп", "الفطر كاب", "कैप मशरूम", "Cap si jamur", "Mantar Cap"],
    "Axo the axolotl": ["Axo el ajolote", "Axo der Axolotl", "Axo l'axolotl", "Axo, o axolote", "ウーパールーパーのアクソ", "우파루파 악소", "六角恐龙阿索", "六角恐龍阿索", "Аксолотль Аксо", "الأكسولوتل أكسو", "एक्सो एक्सोलोटल", "Axo si axolotl", "Aksolot Axo"],
    "Berry the strawberry": ["Berry la fresa", "Berry die Erdbeere", "Berry la fragola", "Berry, o morango", "イチゴのベリー", "딸기 베리", "草莓莓莓", "草莓莓莓", "Клубничка Берри", "الفراولة بيري", "बेरी स्ट्रॉबेरी", "Berry si stroberi", "Çilek Berry"],
    "Bamboo the panda": ["Bamboo el panda", "Bamboo der Panda", "Bamboo il panda", "Bamboo, o panda", "パンダのバンブー", "판다 밤부", "熊猫竹竹", "熊貓竹竹", "Панда Бамбу", "الباندا بامبو", "बैम्बू पांडा", "Bamboo si panda", "Panda Bamboo"],
    "Boo the ghost": ["Boo el fantasma", "Boo das Gespenst", "Boo il fantasma", "Boo, o fantasma", "オバケのブー", "유령 부", "幽灵小布", "幽靈小布", "Привидение Бу", "الشبح بو", "बू भूत", "Boo si hantu", "Hayalet Boo"],
    "Ember the dragon": ["Ember el dragón", "Ember der Drache", "Ember il drago", "Ember, o dragão", "ドラゴンのエンバー", "드래곤 엠버", "小龙火火", "小龍火火", "Дракон Эмбер", "التنين إمبر", "एम्बर ड्रैगन", "Ember si naga", "Ejderha Ember"],
    "Honey the bee": ["Honey la abeja", "Honey die Biene", "Honey l'ape", "Honey, a abelha", "ハチのハニー", "꿀벌 허니", "蜜蜂蜜蜜", "蜜蜂蜜蜜", "Пчёлка Хани", "النحلة هَني", "हनी मधुमक्खी", "Honey si lebah", "Arı Honey"],
    "Nova the unicorn": ["Nova el unicornio", "Nova das Einhorn", "Nova l'unicorno", "Nova, o unicórnio", "ユニコーンのノヴァ", "유니콘 노바", "独角兽诺娃", "獨角獸諾娃", "Единорог Нова", "وحيد القرن نوفا", "नोवा यूनिकॉर्न", "Nova si unicorn", "Tek boynuzlu Nova"],
    "Stella the star": ["Stella la estrella", "Stella der Stern", "Stella la stella", "Stella, a estrela", "星のステラ", "별 스텔라", "星星丝黛拉", "星星絲黛拉", "Звёздочка Стелла", "النجمة ستيلا", "स्टेला तारा", "Stella si bintang", "Yıldız Stella"],
    "Nimbus the cloud": ["Nimbus la nube", "Nimbus die Wolke", "Nimbus la nuvola", "Nimbus, a nuvem", "雲のニンバス", "구름 님버스", "云朵云宝", "雲朵雲寶", "Облачко Нимбус", "الغيمة نيمبوس", "निम्बस बादल", "Nimbus si awan", "Bulut Nimbus"],
    "The store isn't responding. Check your connection and try again.": ["La tienda no responde. Comprueba tu conexión e inténtalo de nuevo.", "Der Store antwortet nicht. Prüfe deine Verbindung und versuch es erneut.", "Lo store non risponde. Controlla la connessione e riprova.", "A loja não está respondendo. Verifique sua conexão e tente de novo.", "ストアに接続できません。通信環境を確認して、もう一度お試しください。", "스토어가 응답하지 않아요. 연결을 확인하고 다시 시도해 주세요.", "商店没有响应。请检查网络后重试。", "商店沒有回應。請檢查網路後再試一次。", "Магазин не отвечает. Проверьте соединение и попробуйте снова.", "المتجر لا يستجيب. تحقق من اتصالك وحاول مجددًا.", "स्टोर जवाब नहीं दे रहा। कनेक्शन जाँचें और फिर कोशिश करें।", "Toko tidak merespons. Periksa koneksimu dan coba lagi.", "Mağaza yanıt vermiyor. Bağlantını kontrol edip yeniden dene."],
    "Thank you! The Pass is yours.": ["¡Gracias! El Pase es tuyo.", "Danke! Der Pass gehört dir.", "Grazie! Il Pass è tuo.", "Obrigado! O Passe é seu.", "ありがとう！パスはあなたのものです。", "고마워요! 패스를 얻었어요.", "谢谢！通行证归你了。", "謝謝！通行證歸你了。", "Спасибо! Пропуск ваш.", "شكرًا! البطاقة أصبحت لك.", "धन्यवाद! पास अब आपका है।", "Terima kasih! Pass jadi milikmu.", "Teşekkürler! Pass artık senin."],
    "The purchase didn't go through.": ["La compra no se ha completado.", "Der Kauf wurde nicht abgeschlossen.", "L'acquisto non è andato a buon fine.", "A compra não foi concluída.", "購入が完了しませんでした。", "구매가 완료되지 않았어요.", "购买未完成。", "購買未完成。", "Покупка не прошла.", "لم تكتمل عملية الشراء.", "खरीदारी पूरी नहीं हुई।", "Pembelian tidak berhasil.", "Satın alma tamamlanmadı."],
    "The purchase is waiting for approval.": ["La compra está pendiente de aprobación.", "Der Kauf wartet auf Genehmigung.", "L'acquisto è in attesa di approvazione.", "A compra está aguardando aprovação.", "購入は承認待ちです。", "구매가 승인을 기다리고 있어요.", "购买正在等待批准。", "購買正在等待核准。", "Покупка ожидает одобрения.", "عملية الشراء بانتظار الموافقة.", "खरीदारी मंज़ूरी का इंतज़ार कर रही है।", "Pembelian menunggu persetujuan.", "Satın alma onay bekliyor."],
    "Nothing to restore on this account.": ["No hay nada que restaurar en esta cuenta.", "Auf diesem Konto gibt es nichts wiederherzustellen.", "Niente da ripristinare su questo account.", "Nada para restaurar nesta conta.", "このアカウントに復元できる購入はありません。", "이 계정에는 복원할 구매가 없어요.", "此账户没有可恢复的购买。", "此帳號沒有可回復的購買。", "На этом аккаунте нечего восстанавливать.", "لا يوجد ما يُستعاد على هذا الحساب.", "इस खाते पर बहाल करने को कुछ नहीं है।", "Tidak ada yang bisa dipulihkan di akun ini.", "Bu hesapta geri yüklenecek bir şey yok."],
}

# La phrase que le système montre en demandant la caméra.
CAMERA = {
    "es": "La cámara frontal sigue la posición de tu cabeza para dibujar la máquina en 3D. No se graba ni se envía ninguna imagen.",
    "de": "Die Frontkamera folgt der Position deines Kopfes, um den Automaten in 3D zu zeichnen. Es wird kein Bild gespeichert oder gesendet.",
    "it": "La fotocamera frontale segue la posizione della tua testa per disegnare la macchina in 3D. Nessuna immagine viene registrata o inviata.",
    "pt": "A câmera frontal segue a posição da sua cabeça para desenhar a máquina em 3D. Nenhuma imagem é gravada ou enviada.",
    "ja": "フロントカメラが頭の位置を追い、マシンを3Dで描きます。映像は保存も送信もされません。",
    "ko": "전면 카메라가 머리 위치를 따라가며 기계를 3D로 그립니다. 영상은 저장되거나 전송되지 않습니다.",
    "zh-Hans": "前置摄像头会跟随你头部的位置，以 3D 方式绘制机器。不会录制或发送任何画面。",
    "zh-Hant": "前置相機會跟隨你頭部的位置，以 3D 方式繪製機台。不會錄製或傳送任何畫面。",
    "ru": "Фронтальная камера следит за положением головы, чтобы рисовать автомат в 3D. Изображение не записывается и не отправляется.",
    "ar": "تتبع الكاميرا الأمامية موضع رأسك لرسم الآلة بالأبعاد الثلاثية. لا تُسجَّل أي صورة ولا تُرسَل.",
    "hi": "फ्रंट कैमरा आपके सिर की जगह देखकर मशीन को 3D में बनाता है। कोई तस्वीर रिकॉर्ड या भेजी नहीं जाती।",
    "id": "Kamera depan mengikuti posisi kepalamu untuk menggambar mesin dalam 3D. Tidak ada gambar yang direkam atau dikirim.",
    "tr": "Ön kamera, makineyi 3D çizmek için başının konumunu izler. Hiçbir görüntü kaydedilmez ve gönderilmez.",
}


def keys():
    """Toutes les phrases anglaises du code."""
    found = []
    pattern = re.compile(r'\bTF?\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"')
    for path in sorted(glob.glob(os.path.join(APP, "*.swift"))):
        for m in pattern.finditer(open(path, encoding="utf-8").read()):
            english = m.group(2).replace('\\"', '"')
            if english not in found:
                found.append(english)
    return found


def main():
    wanted = keys()
    problems = []
    for k in wanted:
        if k not in ROWS:
            problems.append(f"pas de traduction : {k!r}")
    for k, row in ROWS.items():
        if k not in wanted:
            problems.append(f"phrase qui n'est plus dans le code : {k!r}")
        if len(row) != len(LANGS):
            problems.append(f"{len(row)} langues au lieu de {len(LANGS)} : {k!r}")
        for lang, text in zip(LANGS, row):
            if text.count("%@") != k.count("%@"):
                problems.append(f"trous différents ({lang}) : {k!r}")
            if k.startswith(" ") != text.startswith(" "):
                problems.append(f"espace de tête ({lang}) : {k!r}")
    if problems:
        print("\n".join(problems))
        sys.exit(1)
    table = {lang: {k: ROWS[k][i] for k in wanted} for i, lang in enumerate(LANGS)}
    with open(os.path.join(APP, "Strings.json"), "w", encoding="utf-8") as f:
        json.dump(table, f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write("\n")
    for lang in LANGS:
        folder = os.path.join(APP, f"{lang}.lproj")
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, "InfoPlist.strings"), "w", encoding="utf-8") as f:
            f.write('"CFBundleDisplayName" = "Peekaclaw";\n')
            f.write('"NSCameraUsageDescription" = "%s";\n' % CAMERA[lang].replace('"', '\\"'))
    print(f"{len(wanted)} phrases, {len(LANGS)} langues")


if __name__ == "__main__":
    main()
