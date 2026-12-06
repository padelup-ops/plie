// Rewind Mirror : les deux démonstrations de la page, le miroir différé et la molette.
// Tout se passe dans cet onglet : l'image de la caméra, si on l'active, n'est ni enregistrée ni envoyée.
(function () {
  "use strict";

  var SIGNAL = "#ff5b26", TEXT = "#efebe2", DIM = "#948f85";
  var LABEL = '700 11px "Avenir Next Condensed","Roboto Condensed","Arial Narrow",system-ui,sans-serif';
  var MONO = 'ui-monospace,"SF Mono",Menlo,Consolas,monospace';
  var words = {};
  try { words = JSON.parse(document.getElementById("rm-words").textContent); } catch (e) { words = {}; }
  var still = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  // ---------- Outils de dessin ----------

  function alpha(hex, a) {
    var n = parseInt(hex.slice(1), 16);
    return "rgba(" + (n >> 16) + "," + ((n >> 8) & 255) + "," + (n & 255) + "," + a + ")";
  }
  function label(c, text, x, y, color, align, size) {
    c.save();
    c.font = LABEL.replace("11px", (size || 11) + "px");
    c.fillStyle = color || DIM;
    c.textAlign = align || "center";
    c.textBaseline = "middle";
    if ("letterSpacing" in c) c.letterSpacing = "1.4px";
    c.fillText(text, x, y);
    c.restore();
  }
  function digits(c, text, x, y, size, color, align) {
    c.save();
    c.font = "600 " + size + "px " + MONO;
    c.fillStyle = color || TEXT;
    c.textAlign = align || "center";
    c.textBaseline = "middle";
    c.fillText(text, x, y);
    c.restore();
  }
  function roundRect(c, x, y, w, h, r) {
    c.beginPath();
    c.moveTo(x + r, y);
    c.arcTo(x + w, y, x + w, y + h, r);
    c.arcTo(x + w, y + h, x, y + h, r);
    c.arcTo(x, y + h, x, y, r);
    c.arcTo(x, y, x + w, y, r);
    c.closePath();
  }
  function ease(v) { var x = Math.min(1, Math.max(0, v)); return x * x * (3 - 2 * x); }
  function cycle(t, period) { var r = t % period; return r < 0 ? r + period : r; }
  function ready(image) { return image && image.complete && image.naturalWidth > 0; }
  function offsetText(seconds) {
    var text = Math.max(0, seconds).toFixed(1);
    return "−" + (words.comma ? text.replace(".", ",") : text) + " s";
  }

  var scenes = {};

  // ---------- Démonstration 1 : le miroir différé ----------
  // La source est la caméra si on l'a activée, sinon une vraie vidéo de danse qui tourne en boucle. Dans les deux cas le
  // miroir fait comme l'app : il garde les dernières secondes en mémoire et montre l'image d'il y a « delay » secondes.

  var clip = document.getElementById("demo-clip");
  var mirror = {
    delay: 3, stream: null, video: null, frames: [], lastGrab: 0, asked: false, poster: null,
    source: function () {
      if (this.stream && this.video && this.video.readyState >= 2) return this.video;
      if (this.stream || still || !clip) return null;
      // La vidéo n'est lancée qu'au moment où la démonstration arrive à l'écran.
      if (!this.asked) {
        this.asked = true;
        var started = clip.play();
        if (started && started.catch) started.catch(function () {});
      }
      return clip.readyState >= 2 && !clip.paused ? clip : null;
    },
    draw: function (c, w, h, now) {
      var source = this.source();
      c.fillStyle = "#000";
      c.fillRect(0, 0, w, h);
      if (source) return this.play(c, w, h, now, source);
      // Pas de vidéo qui tourne (mouvement réduit demandé, lecture refusée, caméra qui démarre) : une image fixe.
      if (!this.poster) { this.poster = new Image(); this.poster.src = "../assets/3d/demo.webp"; }
      if (ready(this.poster)) this.cover(c, this.poster, this.poster.naturalWidth, this.poster.naturalHeight, 0, 0, w, h);
    },
    inset: function (c, w, h, paint) {
      // En bas à gauche : c'est le côté de la charnière, les coins de l'écran y sont droits.
      var iw = Math.max(64, w * 0.3), ih = iw * 1.3, x = 12, y = h - ih - 12;
      c.save();
      roundRect(c, x, y, iw, ih, 5);
      c.fillStyle = "#000";
      c.fill();
      c.clip();
      paint(x, y, iw, ih);
      c.restore();
      c.strokeStyle = alpha(TEXT, 0.6);
      c.lineWidth = 1;
      roundRect(c, x, y, iw, ih, 5);
      c.stroke();
      c.fillStyle = "rgba(0,0,0,.55)";
      c.fillRect(x + 1, y + 1, iw - 2, 22);
      c.fillStyle = SIGNAL;
      c.beginPath();
      c.arc(x + 11, y + 12, 3, 0, Math.PI * 2);
      c.fill();
      label(c, words.live, x + 19, y + 12.5, TEXT, "left", 10);
    },
    cover: function (c, image, sw, sh, x, y, w, h) {
      var scale = Math.max(w / sw, h / sh), dw = sw * scale, dh = sh * scale;
      c.save();
      c.beginPath();
      c.rect(x, y, w, h);
      c.clip();
      // Retourné comme un miroir. En hauteur, on garde le haut de l'image : c'est là qu'est le visage.
      c.translate(x + w, y);
      c.scale(-1, 1);
      c.drawImage(image, (w - dw) / 2, (h - dh) * 0.25, dw, dh);
      c.restore();
    },
    play: function (c, w, h, now, video) {
      var vw = video.videoWidth, vh = video.videoHeight, self = this;
      if (!vw) return;
      // Douze images par seconde suffisent à l'écran, et la mémoire reste petite.
      if (now - this.lastGrab >= 1 / 12) {
        this.lastGrab = now;
        var small = document.createElement("canvas"), sw = Math.min(400, vw), sh = Math.round(sw * vh / vw);
        small.width = sw;
        small.height = sh;
        small.getContext("2d").drawImage(video, 0, 0, sw, sh);
        this.frames.push({ t: now, image: small });
        while (this.frames.length && this.frames[0].t < now - this.delay - 0.6) this.frames.shift();
      }
      var target = now - this.delay, shown = null;
      for (var i = this.frames.length - 1; i >= 0; i--) if (this.frames[i].t <= target) { shown = this.frames[i]; break; }
      if (shown) {
        this.cover(c, shown.image, shown.image.width, shown.image.height, 0, 0, w, h);
      } else {
        // Le reflet n'existe pas encore : le direct, et un compte à rebours, comme dans l'app.
        this.cover(c, video, vw, vh, 0, 0, w, h);
        c.fillStyle = "rgba(0,0,0,.45)";
        c.fillRect(0, 0, w, h);
        var oldest = this.frames.length ? this.frames[0].t : now;
        label(c, words.warmup, w / 2, h / 2 - Math.min(h * 0.16, 60), TEXT, "center", w < 240 ? 10 : 13);
        digits(c, String(Math.max(1, Math.ceil(oldest - target))), w / 2, h / 2 + 8, Math.min(h * 0.26, 96), SIGNAL);
      }
      this.inset(c, w, h, function (x, y, iw, ih) { self.cover(c, video, vw, vh, x, y, iw, ih); });
    },
    start: function (button, note) {
      var self = this;
      if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) { note.textContent = words.noCamera; return; }
      button.disabled = true;
      navigator.mediaDevices.getUserMedia({ video: { facingMode: "user", width: { ideal: 640 } }, audio: false }).then(function (stream) {
        var video = document.createElement("video");
        video.muted = true;
        video.playsInline = true;
        video.srcObject = stream;
        video.play();
        self.stream = stream;
        self.video = video;
        self.frames = [];
        button.disabled = false;
        button.textContent = words.stop;
        note.textContent = words.cameraOn;
      }).catch(function () {
        button.disabled = false;
        note.textContent = words.noCamera;
      });
    },
    stop: function (button, note) {
      if (this.stream) this.stream.getTracks().forEach(function (track) { track.stop(); });
      this.stream = null;
      this.video = null;
      this.frames = [];
      if (button) button.textContent = words.start;
      if (note) note.textContent = words.cameraOff;
    }
  };
  scenes.mirror = function (c, w, h, t, now) { mirror.draw(c, w, h, now); };

  // ---------- Démonstration 2 : la molette temporelle ----------

  // Le Duo qu'on plie : 41 images rendues avec le modèle 3D, de 180° à 122°. Sur son écran, l'image recule de 10 secondes.
  var wheel = { bend: 0, auto: true, frames: [] };
  function loadWheel() {
    for (var i = 0; i <= 40; i++) {
      var image = new Image();
      image.decoding = "async";
      image.src = "../assets/3d/fold-" + (words.lang || "en") + "-" + (i < 10 ? "0" : "") + i + ".webp";
      wheel.frames.push(image);
    }
  }
  scenes.fold = function (c, w, h, t) {
    if (!wheel.frames.length) loadWheel();
    // Tant que personne ne touche le curseur, le téléphone se plie tout seul pour montrer le geste.
    if (wheel.auto && !still) {
      var m = cycle(t, 6.4);
      wheel.bend = m < 1 ? 0 : m < 2.8 ? ease((m - 1) / 1.8) : m < 4 ? 1 : m < 5.6 ? 1 - ease((m - 4) / 1.6) : 0;
      if (wheel.input) wheel.input.value = Math.round(wheel.bend * 100);
    }
    var bend = wheel.bend, wanted = Math.round(bend * 40), shown = null;
    // L'image voulue, sinon la plus proche déjà chargée.
    for (var d = 0; d <= 40 && !shown; d++) {
      if (ready(wheel.frames[wanted - d])) shown = wheel.frames[wanted - d];
      else if (ready(wheel.frames[wanted + d])) shown = wheel.frames[wanted + d];
    }
    c.fillStyle = "#0d0d0c";
    c.fillRect(0, 0, w, h);
    if (shown) {
      var scale = Math.min(w / shown.naturalWidth, h / shown.naturalHeight);
      var dw = shown.naturalWidth * scale, dh = shown.naturalHeight * scale;
      c.drawImage(shown, (w - dw) / 2, (h - dh) / 2, dw, dh);
    }
    // Les deux mesures du geste : l'angle de la charnière, et l'instant montré à l'écran.
    var size = Math.max(18, Math.min(h * 0.085, 34));
    digits(c, offsetText(3 + bend * 10), 18, 18 + size / 2, size, bend > 0.02 ? SIGNAL : TEXT, "left");
    digits(c, Math.round(180 - bend * 58) + "°", w - 18, 18 + size / 2, size * 0.62, DIM, "right");
  };

  // ---------- Boucle d'affichage ----------

  var stages = [];
  [].forEach.call(document.querySelectorAll("canvas[data-scene]"), function (canvas) {
    var stage = { canvas: canvas, scene: scenes[canvas.getAttribute("data-scene")], visible: true, w: 0, h: 0 };
    if (!stage.scene) return;
    stages.push(stage);
    function fit() {
      var rect = canvas.getBoundingClientRect(), ratio = Math.min(2, window.devicePixelRatio || 1);
      stage.w = rect.width;
      stage.h = rect.height;
      canvas.width = Math.round(rect.width * ratio);
      canvas.height = Math.round(rect.height * ratio);
      stage.ratio = ratio;
    }
    fit();
    if (window.ResizeObserver) new ResizeObserver(fit).observe(canvas); else window.addEventListener("resize", fit);
    if (window.IntersectionObserver) {
      new IntersectionObserver(function (entries) { stage.visible = entries[0].isIntersecting; }, { rootMargin: "80px" }).observe(canvas);
    }
  });
  var origin = performance.now();
  function frame(stamp) {
    var now = stamp / 1000, t = still ? 1.1 : (stamp - origin) / 1000;
    stages.forEach(function (stage) {
      if (!stage.visible || !stage.w) return;
      var c = stage.canvas.getContext("2d");
      c.setTransform(stage.ratio, 0, 0, stage.ratio, 0, 0);
      stage.scene(c, stage.w, stage.h, t, now);
    });
    requestAnimationFrame(frame);
  }
  requestAnimationFrame(frame);

  // ---------- Commandes ----------

  var note = document.getElementById("camera-note"), cameraButton = document.getElementById("camera-button");
  var hud = document.getElementById("mirror-delay");
  [].forEach.call(document.querySelectorAll(".ruler button"), function (button) {
    button.addEventListener("click", function () {
      mirror.delay = Number(button.getAttribute("data-delay"));
      [].forEach.call(document.querySelectorAll(".ruler button"), function (other) {
        other.setAttribute("aria-pressed", other === button ? "true" : "false");
      });
      if (hud) hud.textContent = "−" + mirror.delay + " s";
    });
  });
  if (cameraButton) {
    cameraButton.addEventListener("click", function () {
      if (mirror.stream) mirror.stop(cameraButton, note); else mirror.start(cameraButton, note);
    });
    document.addEventListener("visibilitychange", function () {
      if (document.hidden && mirror.stream) mirror.stop(cameraButton, note);
    });
  }
  // Mouvement réduit demandé : les rendus animés restent sur leur première image.
  if (still) [].forEach.call(document.querySelectorAll("video[autoplay]"), function (video) {
    video.removeAttribute("autoplay");
    video.pause();
  });
  var range = document.getElementById("fold");
  if (range) {
    wheel.input = range;
    var take = function () { wheel.auto = false; wheel.bend = Number(range.value) / 100; };
    range.addEventListener("input", take);
    range.addEventListener("pointerdown", take);
    // Relâché à plat : la démonstration reprend toute seule un peu plus tard.
    range.addEventListener("change", function () {
      if (Number(range.value) < 3) setTimeout(function () { if (Number(range.value) < 3) wheel.auto = true; }, 4000);
    });
  }

  // ---------- Apparition au défilement ----------

  var reveals = document.querySelectorAll("[data-reveal]");
  if (window.IntersectionObserver && !still) {
    var seen = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) { entry.target.classList.add("in"); seen.unobserve(entry.target); }
      });
    }, { rootMargin: "0px 0px -8% 0px" });
    [].forEach.call(reveals, function (el) { seen.observe(el); });
  } else {
    [].forEach.call(reveals, function (el) { el.classList.add("in"); });
  }
})();
