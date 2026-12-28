import { API_BASE, apiFetch, ApiError } from "@/lib/api";
import { forumEventPath } from "@/lib/app-links";

/** Mêmes noms et mêmes fonctions que dans l'application. */
export const EVENT_MODULES = [
  { key: "entry", label: "Entrée", hint: "Contrôle des entrées à la porte" },
  { key: "menu", label: "Menu", hint: "Commander au bar" },
  { key: "wallet", label: "Crédits", hint: "Solde et historique" },
  { key: "ticker", label: "En direct", hint: "Commandes, cadeaux et annonces" },
  { key: "broadcast", label: "Annonces", hint: "Les nouvelles de l’organisateur" },
  { key: "music", label: "Musique", hint: "Vote pour les morceaux" },
  { key: "polymarket", label: "Polymarket", hint: "Répondre OUI ou NON avec ses crédits" },
  { key: "hunt", label: "Chasse au trésor", hint: "Trouver les QR cachés" },
  { key: "battles", label: "Battles", hint: "Affonds en direct" },
  { key: "safety", label: "Sécurité", hint: "Binôme et alerte organisateur" },
  { key: "wifi", label: "Wi-Fi", hint: "Accès Wi-Fi de la salle" },
] as const;

/** « vote » est l'ancien nom du module Musique : les deux suivent la même case. */
export function withModule(modules: Record<string, boolean>, key: string, on: boolean) {
  return key === "music" ? { ...modules, music: on, vote: on } : { ...modules, [key]: on };
}
export function moduleOn(modules: Record<string, boolean>, key: string) {
  // L'application enregistre ce module sous « polymarket_event ».
  if (key === "polymarket") return Boolean(modules.polymarket ?? modules.polymarket_event);
  return Boolean(modules[key] || (key === "music" && modules.vote));
}
export function modulesFrom(keys: string[]) {
  return EVENT_MODULES.reduce<Record<string, boolean>>((all, item) => withModule(all, item.key, keys.includes(item.key)), {});
}

const REASONS: Record<string, string> = {
  INVALID_EVENT_DATES: "La fin doit être après le début.",
  EVENT_COHOST_PERMISSION_DENIED: "Votre rôle ne permet pas cette action sur la soirée.",
  FORUM_PERMISSION_DENIED: "Votre rôle ne permet pas cette action.",
  INVALID_EVENT_BANNER_FILE: "Cette image ne peut pas servir d’affiche.",
};

export function eventErrorMessage(error: unknown): string {
  if (!(error instanceof ApiError)) return "La connexion a échoué. Réessayez dans un instant.";
  const reason = Object.keys(REASONS).find((key) => error.message.includes(key));
  if (reason) return REASONS[reason];
  if (error.status === 403) return "Votre rôle ne permet pas cette action.";
  return /^(HTTP|\{|\[)/.test(error.message) ? "L’action n’a pas abouti. Réessayez dans un instant." : error.message;
}

export const managerPath = (slug: string, eventId?: number) => `/forum/structures/${slug}/events${eventId ? `/${eventId}` : ""}`;
const api = (slug: string, eventId?: number) => `/forum/structures/${encodeURIComponent(slug)}/event-manager${eventId ? `/${eventId}` : ""}`;

export const createEvent = (slug: string, body: object) => apiFetch<{ id: number }>(api(slug), { method: "POST", body: JSON.stringify(body) });
export const patchEvent = (slug: string, eventId: number, body: object) => apiFetch<{ id: number; name: string }>(api(slug, eventId), { method: "PATCH", body: JSON.stringify(body) });

/** Publie, puis donne la page publique à ouvrir. */
export async function publishEvent(slug: string, eventId: number, changes: object = {}) {
  const event = await patchEvent(slug, eventId, { ...changes, publication_status: "PUBLISHED", visibility: "PUBLIC" });
  return { to: forumEventPath(event), state: { justPublished: true, managePath: managerPath(slug, eventId) } };
}

/** L'affiche reste invisible au public tant que la soirée n'est pas publiée (contrôle côté API). */
export async function uploadEventBanner(slug: string, eventId: number, file: File) {
  const files = `/forum/structures/${encodeURIComponent(slug)}/files`;
  const body = new FormData(); body.append("file", file); body.append("purpose", "BANNER");
  const uploaded = await apiFetch<{ id: string }>(files, { method: "POST", body });
  // Rattachée d'abord à la soirée : c'est elle qui décide ensuite de la visibilité.
  await patchEvent(slug, eventId, { banner_file_id: uploaded.id, banner_url: `${API_BASE}/forum/public/files/${uploaded.id}` });
  await apiFetch(`${files}/${uploaded.id}/visibility`, { method: "PATCH", body: JSON.stringify({ visibility: "PUBLIC", confirm_public: true }) });
}
