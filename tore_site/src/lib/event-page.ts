import { toLocalInput } from "@/lib/api-date";
import { modulesFrom } from "@/lib/event-manager";

export type EventDraft = { theme: string; name: string; date: string; startTime: string; endTime: string; endDate: string; venue: string; address: string; city: string; lat: number | null; lng: number | null; description: string; price: string; capacity: string; modules: Record<string, boolean> };
export type EventTemplate = { theme: string; label: string; about: string; name: string; startTime: string; endTime: string; description: string; modules: string[] };

export const EVENT_TEMPLATES: EventTemplate[] = [
  { theme: "classique", label: "Soirée étudiante", about: "Bar, entrée à la porte et fil en direct.", name: "Soirée étudiante", startTime: "21:00", endTime: "03:00", modules: ["entry", "menu", "ticker", "broadcast"],
    description: "On vous attend pour une soirée entre étudiants : musique, bar et bonne ambiance jusqu’au bout de la nuit.\n\nPensez à votre carte d’étudiant et à une pièce d’identité." },
  { theme: "bal", label: "Bal ou gala", about: "Une page élégante, avec tenue et accueil.", name: "Bal annuel", startTime: "20:00", endTime: "03:00", modules: ["entry", "menu", "music", "broadcast"],
    description: "Le comité a le plaisir de vous inviter à son bal annuel.\n\nAccueil dès l’ouverture des portes, puis place à la piste de danse.\n\nTenue de soirée souhaitée." },
  { theme: "concert", label: "Concert ou DJ", about: "Le public vote pour les morceaux.", name: "Concert live", startTime: "20:00", endTime: "01:00", modules: ["entry", "menu", "music", "broadcast"],
    description: "Une soirée de musique en direct.\n\nPendant la soirée, votez pour les prochains morceaux depuis l’application TORÈ." },
  { theme: "jeux", label: "Jeux et défis", about: "Chasse au trésor, battles et pronostics.", name: "Soirée défis", startTime: "19:00", endTime: "00:00", modules: ["entry", "menu", "hunt", "battles", "polymarket", "broadcast"],
    description: "Formez votre équipe et relevez les défis de la soirée.\n\nChasse au trésor, battles et pronostics se jouent dans l’application TORÈ." },
  { theme: "afterwork", label: "Afterwork", about: "Un verre détendu en début de soirée.", name: "Afterwork", startTime: "17:00", endTime: "22:00", modules: ["menu", "wallet", "broadcast"],
    description: "On se retrouve après les cours pour boire un verre, sans programme et sans prise de tête.\n\nVenez comme vous êtes." },
];
export const BLANK_TEMPLATE: EventTemplate = { theme: "classique", label: "Page vierge", about: "", name: "", startTime: "21:00", endTime: "03:00", description: "", modules: ["entry", "broadcast"] };

export function draftFromTemplate(template: EventTemplate, city = ""): EventDraft {
  const { theme, name, startTime, endTime, description, modules } = template;
  return { theme, name, startTime, endTime, description, modules: modulesFrom(modules), date: "", endDate: "", venue: "", address: "", city, lat: null, lng: null, price: "", capacity: "" };
}

type SavedEvent = { name: string; description?: string | null; startsAt?: string | null; endsAt?: string | null; venue?: string | null; address?: string | null; city?: string | null; lat?: number | null; lng?: number | null; capacity?: number | null; entryPriceCents: number; modulesOn: Record<string, boolean>; theme?: string | null };
export function draftFromEvent(event: SavedEvent): EventDraft {
  const [date = "", startTime = ""] = toLocalInput(event.startsAt).split("T");
  const [lastDay = "", endTime = ""] = toLocalInput(event.endsAt).split("T");
  const sameNight = date && eventDates(date, startTime, endTime).end.getTime() === new Date(`${lastDay}T${endTime}`).getTime();
  return { theme: event.theme || "classique", name: event.name, date, startTime, endTime, endDate: sameNight ? "" : lastDay, venue: event.venue || "", address: event.address || "", city: event.city || "", lat: event.lat ?? null, lng: event.lng ?? null, description: event.description || "", price: event.entryPriceCents ? String(event.entryPriceCents / 100) : "", capacity: event.capacity?.toString() || "", modules: event.modulesOn || {} };
}

/** Une heure de fin plus petite que l'heure de début veut dire « le lendemain ». */
export function eventDates(date: string, startTime: string, endTime: string, endDate = "") {
  const start = new Date(`${date}T${startTime}`);
  const end = new Date(`${endDate || date}T${endTime}`);
  if (!endDate && end <= start) end.setDate(end.getDate() + 1);
  return { start, end };
}

export function draftBody(draft: EventDraft) {
  const { start, end } = eventDates(draft.date, draft.startTime, draft.endTime, draft.endDate);
  return {
    name: draft.name.trim(), description: draft.description.trim() || null, starts_at: start.toISOString(), ends_at: end.toISOString(),
    venue: draft.venue.trim() || null, address: draft.address.trim() || null, city: draft.city.trim() || null, lat: draft.lat, lng: draft.lng, capacity: draft.capacity ? Number(draft.capacity) : null,
    entry_price_cents: Math.round(Number(draft.price || 0) * 100), modules_on: draft.modules, theme: draft.theme,
  };
}

/** Ce qui empêche d'enregistrer, dit simplement ; null si tout est bon. */
export function draftProblem(draft: EventDraft): string | null {
  if (draft.name.trim().length < 2) return "Donnez un nom à la soirée.";
  if (!draft.date) return "Choisissez la date de la soirée.";
  if (!draft.startTime || !draft.endTime) return "Indiquez l’heure de début et l’heure de fin.";
  const { start, end } = eventDates(draft.date, draft.startTime, draft.endTime, draft.endDate);
  return end <= start ? "La fin doit être après le début." : null;
}
