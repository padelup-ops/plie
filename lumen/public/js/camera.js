// Caméra arrière. Les images ne quittent jamais l'appareil.
let stream = null;

export const camera = { ok: false, w: 1280, h: 720, error: null };

export async function startCamera(video, { eco = false } = {}) {
  camera.error = null;
  if (stream && stream.active) return attach(video);
  try {
    if (!navigator.mediaDevices?.getUserMedia) throw Object.assign(new Error('unsupported'), { name: 'NotFoundError' });
    stream = await navigator.mediaDevices.getUserMedia({
      audio: false,
      video: {
        facingMode: { ideal: 'environment' },
        width: { ideal: eco ? 640 : 1280 },
        height: { ideal: eco ? 480 : 720 },
        frameRate: { ideal: 30, max: 30 },
      },
    });
    await attach(video);
    if (!camera.ok) throw Object.assign(new Error('no frames'), { name: 'NotReadableError' });
  } catch (e) {
    camera.ok = false;
    camera.error = e?.name === 'NotAllowedError' || e?.name === 'SecurityError' ? 'denied' : 'none';
    stopCamera(video);
  }
  return camera;
}

// Branche le flux sur un élément <video> (scène de jeu ou fenêtre de scan).
async function attach(video) {
  if (video.srcObject !== stream) video.srcObject = stream;
  video.setAttribute('playsinline', '');
  video.muted = true;
  await video.play().catch(() => {});
  await new Promise((r) => {
    if (video.videoWidth) return r();
    video.addEventListener('loadedmetadata', r, { once: true });
    setTimeout(r, 2500);
  });
  camera.w = video.videoWidth || 1280;
  camera.h = video.videoHeight || 720;
  camera.ok = video.videoWidth > 0;
  return camera;
}

export function stopCamera(video) {
  if (stream) for (const tr of stream.getTracks()) tr.stop();
  stream = null;
  if (video) video.srcObject = null;
  camera.ok = false;
}

// iOS met la vidéo en pause quand on quitte Safari : on relance au retour.
export function resumeCamera(video) {
  if (stream && video.paused) video.play().catch(() => {});
  if (video.videoWidth) { camera.w = video.videoWidth; camera.h = video.videoHeight; }
}
