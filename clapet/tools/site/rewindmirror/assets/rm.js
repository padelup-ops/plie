// Rewind Mirror : les planches animées et les deux démonstrations de la page.
// Tout se passe dans cet onglet : l'image de la caméra, si on l'active, n'est ni enregistrée ni envoyée.
(function () {
  "use strict";

  var INK = "#0a0a0a", LINE = "#383531", SIGNAL = "#ff5b26", TEXT = "#efebe2", DIM = "#948f85";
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
  function line(c, x1, y1, x2, y2, color, width, dash, phase) {
    c.save();
    c.beginPath();
    c.moveTo(x1, y1);
    c.lineTo(x2, y2);
    c.strokeStyle = color;
    c.lineWidth = width || 1.5;
    c.lineCap = "round";
    if (dash) { c.setLineDash(dash); c.lineDashOffset = phase || 0; }
    c.stroke();
    c.restore();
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
  // Le geste : lever les bras en sautant, 1,6 s, puis attendre.
  function lift(t, period) { var m = cycle(t, period || 5); return m < 1.6 ? Math.sin(Math.PI * m / 1.6) : 0; }

  function figure(c, x, feet, height, up, color, width) {
    var ground = feet - up * height * 0.07;
    var hip = ground - height * 0.42, neck = ground - height * 0.76, radius = height * 0.09;
    var w = width || 2;
    line(c, x, hip, x - height * 0.11, ground, color, w);
    line(c, x, hip, x + height * 0.11, ground, color, w);
    line(c, x, hip, x, neck, color, w);
    var shoulder = neck + height * 0.03, angle = (-72 + 128 * up) * Math.PI / 180, reach = height * 0.3;
    [-1, 1].forEach(function (side) {
      line(c, x, shoulder, x + side * Math.cos(angle) * reach, shoulder - Math.sin(angle) * reach, color, w);
    });
    c.save();
    c.beginPath();
    c.arc(x, neck - radius - height * 0.015, radius, 0, Math.PI * 2);
    c.strokeStyle = color;
    c.lineWidth = w;
    c.stroke();
    c.restore();
  }
  function pulse(c, x, y, t) {
    [0, 0.5].forEach(function (offset) {
      var beat = cycle(t * 0.9 + offset, 1);
      c.beginPath();
      c.arc(x, y, 6 + 24 * beat, 0, Math.PI * 2);
      c.strokeStyle = alpha(SIGNAL, 0.9 * (1 - beat));
      c.lineWidth = 2;
      c.stroke();
    });
    c.beginPath();
    c.arc(x, y, 5, 0, Math.PI * 2);
    c.fillStyle = SIGNAL;
    c.fill();
  }
  function backdrop(c, w, h, t) {
    c.fillStyle = "#0d0d0c";
    c.fillRect(0, 0, w, h);
    c.fillStyle = alpha(TEXT, 0.1);
    for (var y = 13; y < h; y += 26) for (var x = 13; x < w; x += 26) c.fillRect(x, y, 1, 1);
    var arm = 14;
    c.strokeStyle = alpha(DIM, 0.8);
    c.lineWidth = 1;
    [[8.5, 8.5, 1, 1], [w - 8.5, 8.5, -1, 1], [8.5, h - 8.5, 1, -1], [w - 8.5, h - 8.5, -1, -1]].forEach(function (k) {
      c.beginPath();
      c.moveTo(k[0], k[1] + k[3] * arm);
      c.lineTo(k[0], k[1]);
      c.lineTo(k[0] + k[2] * arm, k[1]);
      c.stroke();
    });
    var sweep = h * cycle(t * 0.16, 1);
    line(c, 0, sweep, w, sweep, alpha(SIGNAL, 0.13), 1);
    digits(c, "T+" + ("0" + cycle(t, 60).toFixed(1)).slice(-4), 20, 22, 10, alpha(DIM, 0.8), "left");
  }
  function offsetText(seconds) {
    var text = Math.max(0, seconds).toFixed(1);
    return "−" + (words.comma ? text.replace(".", ",") : text) + " s";
  }

  // ---------- Les planches ----------

  var scenes = {
    // Le geste, puis son reflet deux secondes après.
    echo: function (c, w, h, t) {
      backdrop(c, w, h, t);
      var delay = 2, ground = h * 0.76, tall = Math.min(h * 0.46, w * 0.36);
      var liveX = w * 0.25, screenX = w * 0.72, sw = tall * 0.92, sh = tall * 1.42;
      var top = ground + tall * 0.1 - sh;
      line(c, w * 0.06, ground, w * 0.94, ground, LINE, 1);
      figure(c, liveX, ground, tall, lift(t), TEXT);
      label(c, words.youNow, liveX, ground + 20, TEXT);
      c.strokeStyle = alpha(TEXT, 0.85);
      c.lineWidth = 1.5;
      roundRect(c, screenX - sw / 2, top, sw, sh, 10);
      c.stroke();
      figure(c, screenX, ground, tall * 0.86, lift(t - delay), SIGNAL, 2.4);
      label(c, words.screenLater, screenX, ground + tall * 0.1 + 20, SIGNAL);
      var fromX = liveX + tall * 0.42, toX = screenX - sw / 2 - 10, y = ground - tall * 0.5;
      if (toX - fromX > 24) {
        line(c, fromX, y, toX, y, DIM, 1.5, [5, 6], t * 26);
        line(c, toX, y, toX - 7, y - 5, DIM);
        line(c, toX, y, toX - 7, y + 5, DIM);
        digits(c, "−2 s", (fromX + toX) / 2, y - 16, 15, TEXT);
      }
    },

    // Duo ouvert : les caméras arrière filment, l'écran extérieur renvoie le reflet.
    outer: function (c, w, h, t) {
      backdrop(c, w, h, t);
      var delay = 2, ground = h * 0.8, tall = Math.min(h * 0.4, w * 0.3);
      var subjectX = w * 0.2, phoneX = w * 0.58, coachX = w * 0.86, chest = ground - tall * 0.58;
      var slabTop = chest - tall * 0.3, slabH = tall * 0.6;
      line(c, w * 0.06, ground, w * 0.94, ground, LINE, 1);
      figure(c, subjectX, ground, tall, lift(t), TEXT);
      figure(c, coachX, ground, tall * 0.94, 0.12, DIM);
      c.fillStyle = TEXT;
      roundRect(c, phoneX - 4, slabTop, 8, slabH, 3);
      c.fill();
      c.fillStyle = SIGNAL;
      c.fillRect(phoneX - 7, slabTop + 12, 3, slabH - 20);
      label(c, words.filmed, subjectX, ground + 20, TEXT);
      label(c, words.you, coachX, ground + 20, DIM);
      var flow = t * 26, near = subjectX + tall * 0.4;
      line(c, near, slabTop + 6, phoneX - 12, slabTop + 6, alpha(TEXT, 0.7), 1.5, [5, 6], flow);
      line(c, near, chest + 6, phoneX - 12, chest + 6, SIGNAL, 1.5, [5, 6], -flow);
      line(c, phoneX + 12, chest, coachX - tall * 0.3, chest, DIM, 1.5, [5, 6], flow);
      var gh = Math.min(h * 0.34, tall * 0.9), gw = gh * 0.68;
      var gx = phoneX - gw / 2, gy = Math.max(30, slabTop - gh - 22);
      c.strokeStyle = SIGNAL;
      c.lineWidth = 1.5;
      roundRect(c, gx, gy, gw, gh, 8);
      c.stroke();
      figure(c, phoneX, gy + gh - 10, gh * 0.7, lift(t - delay), SIGNAL, 2);
      line(c, phoneX - 5, slabTop + 12, gx + 4, gy + gh, alpha(SIGNAL, 0.6), 1, [2, 4]);
      label(c, words.outerScreen + "  −2 s", phoneX, gy - 13, SIGNAL);
    }
  };

  // ---------- Démonstration 1 : le miroir différé ----------

  var mirror = {
    delay: 3, stream: null, video: null, frames: [], lastGrab: 0, since: 0,
    draw: function (c, w, h, t, now) {
      if (this.stream && this.video && this.video.readyState >= 2) return this.drawCamera(c, w, h, now);
      // Sans caméra : le personnage dessiné, en direct dans la vignette, en différé en grand.
      backdrop(c, w, h, t);
      var ground = h * 0.84, tall = Math.min(h * 0.6, w * 0.5);
      line(c, w * 0.06, ground, w * 0.94, ground, LINE, 1);
      figure(c, w * 0.56, ground, tall, lift(t - this.delay, 4.2), SIGNAL, 3);
      this.inset(c, w, h, function (x, y, iw, ih) {
        figure(c, x + iw / 2, y + ih - 10, ih * 0.72, lift(t, 4.2), TEXT, 1.6);
      });
    },
    inset: function (c, w, h, paint) {
      var iw = Math.max(88, w * 0.2), ih = iw * 1.2, x = w - iw - 14, y = h - ih - 14;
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
      // Retourné comme un miroir.
      c.translate(x + w, y);
      c.scale(-1, 1);
      c.drawImage(image, (w - dw) / 2, (h - dh) / 2, dw, dh);
      c.restore();
    },
    drawCamera: function (c, w, h, now) {
      var video = this.video, vw = video.videoWidth, vh = video.videoHeight, self = this;
      if (!vw) return;
      // Douze images par seconde suffisent à l'écran, et la mémoire reste petite.
      if (now - this.lastGrab >= 1 / 12) {
        this.lastGrab = now;
        var small = document.createElement("canvas"), sw = 400, sh = Math.round(400 * vh / vw);
        small.width = sw;
        small.height = sh;
        small.getContext("2d").drawImage(video, 0, 0, sw, sh);
        this.frames.push({ t: now, image: small });
        while (this.frames.length && this.frames[0].t < now - this.delay - 0.6) this.frames.shift();
      }
      var target = now - this.delay, shown = null;
      for (var i = this.frames.length - 1; i >= 0; i--) if (this.frames[i].t <= target) { shown = this.frames[i]; break; }
      c.fillStyle = "#000";
      c.fillRect(0, 0, w, h);
      if (shown) {
        this.cover(c, shown.image, shown.image.width, shown.image.height, 0, 0, w, h);
      } else {
        // Le reflet n'existe pas encore : le direct, et un compte à rebours, comme dans l'app.
        this.cover(c, video, vw, vh, 0, 0, w, h);
        c.fillStyle = "rgba(0,0,0,.45)";
        c.fillRect(0, 0, w, h);
        var oldest = this.frames.length ? this.frames[0].t : now;
        label(c, words.warmup, w / 2, h / 2 - Math.min(h * 0.16, 60), TEXT, "center", 13);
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
  scenes.mirror = function (c, w, h, t, now) { mirror.draw(c, w, h, t, now); };

  // ---------- Démonstration 2 : la molette temporelle ----------

  var wheel = { bend: 0, auto: true, clock: 0, last: 0, held: 0 };
  scenes.fold = function (c, w, h, t, now) {
    backdrop(c, w, h, t);
    // Tant que personne ne touche le curseur, la planche se plie toute seule pour montrer le geste.
    if (wheel.auto && !still) {
      var m = cycle(t, 5.2);
      wheel.bend = m < 0.8 ? 0 : m < 2.3 ? ease((m - 0.8) / 1.5) : m < 3.1 ? 1 : m < 4.4 ? 1 - ease((m - 3.1) / 1.3) : 0;
      if (wheel.input) wheel.input.value = Math.round(wheel.bend * 100);
    }
    var bend = wheel.bend, dt = wheel.last ? Math.min(0.1, now - wheel.last) : 0;
    wheel.last = now;
    // Le miroir avance tant que le téléphone est à plat ; plié, l'image s'arrête et recule.
    if (bend < 0.02) { wheel.clock += dt; wheel.held = wheel.clock; }
    var back = bend * 10, shownAt = (bend < 0.02 ? wheel.clock : wheel.held) - back;

    var left = w * 0.1, right = w * 0.9, track = h * 0.2, head = right - (right - left) * bend;
    digits(c, offsetText(back), w / 2, h * 0.095, Math.min(h * 0.1, 40), bend > 0.02 ? SIGNAL : TEXT);
    for (var step = 0; step <= 10; step++) {
      var x = left + (right - left) * step / 10;
      line(c, x, track - (step % 5 === 0 ? 8 : 4), x, track, alpha(TEXT, 0.45), 1);
    }
    line(c, left, track, right, track, alpha(TEXT, 0.45), 1);
    line(c, head, track, right, track, SIGNAL, 3);
    line(c, head, track - 12, head, track + 12, SIGNAL, 2);
    label(c, "−10 s", left, track + 20, DIM, "left");
    label(c, words.now, right, track + 20, DIM, "right");

    // L'écran : le personnage à l'instant montré.
    var sh = h * 0.36, sw = sh * 0.74, sx = w / 2 - sw / 2, sy = h * 0.3;
    c.strokeStyle = alpha(TEXT, 0.85);
    c.lineWidth = 1.5;
    roundRect(c, sx, sy, sw, sh, 9);
    c.stroke();
    figure(c, w / 2, sy + sh - 12, sh * 0.72, lift(shownAt, 4.2), SIGNAL, 2.4);

    // Le téléphone vu par la tranche.
    var hx = w / 2, hy = h * 0.9, half = Math.min(w * 0.3, h * 0.3), tilt = bend * 29 * Math.PI / 180;
    var rx = Math.cos(tilt) * half, ry = Math.sin(tilt) * half;
    line(c, hx - half, hy, hx + half, hy, LINE, 1.5, [4, 5]);
    line(c, hx, hy, hx - rx, hy - ry, TEXT, 6);
    line(c, hx, hy, hx + rx, hy - ry, TEXT, 6);
    c.fillStyle = SIGNAL;
    c.beginPath();
    c.arc(hx, hy, 5, 0, Math.PI * 2);
    c.fill();
    digits(c, Math.round(180 - bend * 58) + "°", hx, hy + 20, 13, DIM);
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
