"""Met une image de free-exercise-3d (domaine public, CC0) aux couleurs de Carrure.

Chaque image est triée en quelques aplats : papier, ombre au sol, corps clair, corps foncé, muscles principaux et
secondaires, et un filet entre les parties. Aucun dégradé, comme le reste de l'app. Le mouvement n'est pas touché.
"""
import cv2
import numpy as np

PAPER, GROUND, LIGHT, DARK, DEEP, SIDE, MAIN, INK = range(8)
DISC = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15))
INSIDE = np.ones((9, 9), np.uint8)
PEN = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
DOT = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (9, 9))


def soft(mask, sigma):
    """Une forme aux bords lisses : la compression de la vidéo d'origine laisse des dents."""
    return cv2.GaussianBlur(mask.astype(np.float32), (0, 0), sigma) > 0.5


def longer(mask, size):
    """Ne garde que les traits d'au moins size pixels."""
    _, label, stats, _ = cv2.connectedComponentsWithStats(mask, connectivity=8)
    big = np.flatnonzero(np.maximum(stats[:, 2], stats[:, 3]) > size)
    return np.isin(label, big[big > 0]).astype(np.uint8)


def lines(rgb, solid):
    """Un filet là où une partie passe devant une autre (un bras sur le buste, un haltère devant l'épaule)."""
    grey = cv2.GaussianBlur(cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY), (0, 0), 1.4)
    edge = cv2.Canny(grey, 38, 95, L2gradient=True)
    edge[cv2.erode(solid.astype(np.uint8), INSIDE) == 0] = 0
    return cv2.dilate(longer(edge, 26), PEN) > 0


def cables(rgb):
    """Les câbles, deux ou trois pixels de large : plus sombres que ce qui les entoure des deux côtés, et bleutés.
    L'ombre d'une barre au sol est aussi fine, mais elle tire vers le jaune."""
    grey = cv2.GaussianBlur(cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY), (0, 0), 0.8)
    blue = cv2.blur(rgb[..., 2].astype(np.float32) - rgb[..., 0], (3, 3)) > 0
    thin = ((cv2.morphologyEx(grey, cv2.MORPH_BLACKHAT, DOT) > 17) & blue).astype(np.uint8)
    return cv2.dilate(longer(cv2.morphologyEx(thin, cv2.MORPH_CLOSE, DOT), 70), PEN) > 0


def sort(rgb):
    """rgb : image 1080 × 1080 × 3 (uint8). Rend l'ombre au sol, la silhouette (corps et matériel) et les tons."""
    a = cv2.GaussianBlur(rgb, (0, 0), 1.6).astype(np.float32)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    luma = 0.3 * r + 0.59 * g + 0.11 * b
    red = cv2.GaussianBlur((r - g) / np.maximum(r, 1), (0, 0), 3)
    # Plus sombre que l'ombre au sol : c'est le corps ou le matériel. Dans les reflets clairs, c'est la teinte qui
    # tranche : le fond tire vers le jaune, le corps vers le bleu.
    thing = (luma < 194) | (red > 0.1) | ((b - r > 2.5) & (luma < 226))
    solid = soft(thing, 2) | soft(thing & (luma < 200), 1)            # la seconde forme garde les câbles, très fins
    solid = (cv2.medianBlur(solid.astype(np.uint8), 5) > 0) | cables(rgb)
    smooth = cv2.GaussianBlur(luma, (0, 0), 5)
    tone = np.where(smooth > 138, LIGHT, np.where(smooth > 82, DARK, DEEP)).astype(np.uint8)
    # Dans la vidéo, un muscle principal est rouge vif, un secondaire tire sur l'orange et reste plus pâle.
    # Autour du premier, le rouge s'éteint en dégradé : ce liseré lui appartient encore.
    warm = cv2.GaussianBlur((g - b) / np.maximum(r - np.minimum(g, b), 1), (0, 0), 3)
    core = cv2.morphologyEx(((red > 0.62) | ((red > 0.42) & (warm < 0.085))).astype(np.uint8), cv2.MORPH_OPEN, DOT)
    main = (cv2.dilate(core, DISC) > 0) & (red > 0.33)
    side = cv2.morphologyEx(((red > 0.3) & ~main).astype(np.uint8), cv2.MORPH_OPEN, DOT) > 0
    tone = cv2.medianBlur(np.where(main, MAIN, np.where(side, SIDE, tone)).astype(np.uint8), 11)
    tone = np.where(lines(rgb, solid), DEEP, tone).astype(np.uint8)
    # L'ombre au sol : seulement ce qui dépasse du corps, avec un peu de marge dessous.
    ground = cv2.morphologyEx(((luma < 224) & ~solid).astype(np.uint8), cv2.MORPH_OPEN, DISC)
    return soft(cv2.dilate(ground, DISC), 5), solid, tone
