// RetroFold : le rendu matériel de l'hôte libretro (lrhost.c), pour les cœurs qui dessinent avec Vulkan (la 3DS).
// Le pilote est MoltenVK (Vulkan sur Metal), ouvert avec dlopen. Le cœur dessine dans sa propre image ; l'hôte la
// recopie en mémoire à chaque trame, et l'app l'affiche comme les images des autres cœurs.
#pragma once

#include <stdbool.h>
#include <stdint.h>

/// Le chemin du pilote Vulkan (le binaire du framework MoltenVK). Il n'est ouvert que si un cœur demande Vulkan.
void lrvk_set_driver(const char *path);

/// Les commandes d'environnement du rendu matériel. -1 : pas une de celles-là ; sinon 0 ou 1, la réponse au cœur.
int lrvk_environment(unsigned command, void *data);

/// Vrai quand le cœur a demandé un contexte Vulkan (pendant retro_load_game) et que l'hôte l'a accepté.
bool lrvk_requested(void);

/// Crée l'instance et le périphérique (par la négociation du cœur s'il en propose une), puis appelle le
/// context_reset du cœur. À appeler quand retro_load_game a répondu vrai.
bool lrvk_start(void);

/// Vrai entre lrvk_start réussi et lrvk_stop.
bool lrvk_alive(void);

/// Recopie l'image que le cœur vient de donner (set_image) : largeur x hauteur pixels, octets R, V, B, A.
bool lrvk_read(unsigned width, unsigned height, uint32_t *rgba);

/// Appelle le context_destroy du cœur. Avant retro_unload_game (comme RetroArch).
void lrvk_stop(void);

/// Libère tout ce qui est à Vulkan et oublie la demande du cœur. Après retro_unload_game et retro_deinit.
void lrvk_destroy(void);

/// La dernière erreur, ou une chaîne vide ; et le nom du processeur graphique une fois le contexte créé.
const char *lrvk_error(void);
const char *lrvk_device_name(void);

/// Nombre d'images recopiées depuis lrvk_start (pour les essais).
uint64_t lrvk_frames(void);
