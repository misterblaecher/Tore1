import { API_BASE } from "@/lib/api";

const configured = (import.meta.env.VITE_APP_URL ?? "").toString().trim().replace(/\/+$/, "");

/** Application TORÈ (version web), reliée à la même API que le Forum. */
export const APP_URL = configured || (API_BASE.includes("localhost") ? "http://localhost:7357" : "https://tore-app-web.onrender.com");

// L'app Flutter web utilise des routes en « # » : aucun réglage serveur requis.
export const appEventUrl = (eventId: number) => `${APP_URL}/#/event/${eventId}`;
export const appStructureUrl = (structureId: number) => `${APP_URL}/#/orga/${structureId}`;

/** Page publique d'une soirée ; même slug que `_event_slug` côté API. */
export function forumEventPath(event: { id: number; name: string }) {
  const slug = event.name.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase()
    .replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 180) || "event";
  return `/forum/events/${slug}-${event.id}`;
}
