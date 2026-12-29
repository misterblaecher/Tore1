import { ReactNode, useEffect, useRef, useState } from "react";
import { ImagePlus } from "lucide-react";
import { DateField, DayShortcuts, TimeField } from "@/components/forum/DateTimeFields";
import { EventModules } from "@/components/forum/EventModules";
import { VenuePicker } from "@/components/forum/VenuePicker";
import { eventDates, EventDraft, EVENT_TEMPLATES } from "@/lib/event-page";

const dayFormat = new Intl.DateTimeFormat("fr-BE", { weekday: "long", day: "numeric", month: "long" });

export function eventCover(url?: string | null) {
  // Si l'image ne charge pas, le décor du modèle reste visible derrière.
  return url ? { backgroundImage: `linear-gradient(90deg, rgba(8,8,9,.9) 0%, rgba(8,8,9,.6) 55%, rgba(8,8,9,.35) 100%), url("${url}"), var(--event-bg)` } : undefined;
}

/** La page publique de la soirée, où chaque texte se modifie sur place. */
export function EventPageForm({ value, onChange, organizer, structure, coverUrl, poster, onPoster, disabled, children }: {
  value: EventDraft; onChange: (value: EventDraft) => void; organizer: string; structure: string; coverUrl?: string | null; poster?: File | null; onPoster: (file: File) => void; disabled?: boolean; children?: ReactNode;
}) {
  // Une adresse peut arriver après coup : elle complète la dernière saisie, sans l’écraser.
  const latest = useRef(value); latest.current = value;
  const set = (changes: Partial<EventDraft>) => { latest.current = { ...latest.current, ...changes }; onChange(latest.current); };
  // Avancer le premier jour ne doit pas laisser le dernier jour derrière lui.
  const setDay = (date: string) => set({ date, endDate: value.endDate && value.endDate < date ? date : value.endDate });
  const [preview, setPreview] = useState<string | null>(null);
  useEffect(() => {
    if (!poster) { setPreview(null); return; }
    const url = URL.createObjectURL(poster); setPreview(url);
    return () => URL.revokeObjectURL(url);
  }, [poster]);
  const dated = Boolean(value.date && value.startTime && value.endTime);
  const { start, end } = eventDates(value.date, value.startTime, value.endTime, value.endDate);
  const hint = !dated ? null : end <= start ? "La fin doit être après le début." : start < new Date() ? "Attention : cette date est déjà passée." : `${dayFormat.format(start)}, ${value.startTime} → ${dayFormat.format(end)}, ${value.endTime}`;

  return <fieldset className="forum-event-page forum-page-form" data-theme={value.theme} disabled={disabled}>
    <div className="forum-swatches" role="group" aria-label="Style de la page">{EVENT_TEMPLATES.map((item) => <button type="button" key={item.theme} className="forum-event-page" data-theme={item.theme} aria-pressed={value.theme === item.theme} onClick={() => set({ theme: item.theme })}><i />{item.label}</button>)}</div>
    <section className="forum-public-hero" style={eventCover(preview ?? coverUrl)}>
      <span className="forum-eyebrow">Organisé par {organizer}</span>
      <input className="is-title" aria-label="Nom de la soirée" required minLength={2} maxLength={180} placeholder="Nom de la soirée" value={value.name} onChange={(e) => set({ name: e.target.value })} />
      <textarea aria-label="Description" maxLength={10000} placeholder="Décrivez la soirée : thème, tenue, infos pratiques…" value={value.description} onChange={(e) => set({ description: e.target.value })} />
      <label className="forum-button forum-button--ghost forum-page-form__poster"><ImagePlus size={15} /> {preview || coverUrl ? "Changer l’affiche" : "Ajouter une affiche"}<input type="file" accept="image/*" aria-label="Affiche" onChange={(e) => { const file = e.target.files?.[0]; if (file) onPoster(file); }} /></label>
    </section>
    <section className="forum-public-grid">
      <article className="forum-card"><h2>Quand</h2>
        <DayShortcuts value={value.date} onChange={setDay} />
        <DateField label="Date" value={value.date} onChange={setDay} />
        <div className="forum-fields"><TimeField label="Début" value={value.startTime} onChange={(startTime) => set({ startTime })} /><TimeField label="Fin" value={value.endTime} from={value.endDate ? undefined : value.startTime || undefined} onChange={(endTime) => set({ endTime })} /></div>
        <label className="is-check"><input type="checkbox" checked={Boolean(value.endDate)} disabled={!value.date} onChange={(e) => set({ endDate: e.target.checked ? value.date : "" })} />Dure plusieurs jours</label>
        {value.endDate ? <DateField label="Dernier jour" min={value.date} value={value.endDate} onChange={(endDate) => set({ endDate })} /> : null}
        {hint ? <p className="forum-muted" role="status">{hint}</p> : null}
      </article>
      <article className="forum-card"><h2>Entrée</h2>
        <div className="forum-fields"><label>Prix d’entrée (€)<input type="number" min="0" max="10000" step="0.01" placeholder="Gratuit" value={value.price} onChange={(e) => set({ price: e.target.value })} /></label><label>Nombre de places<input type="number" min="1" max="1000000" placeholder="Illimité" value={value.capacity} onChange={(e) => set({ capacity: e.target.value })} /></label></div>
      </article>
    </section>
    <section className="forum-card forum-venue-card"><h2>Où</h2><VenuePicker value={value} structure={structure} disabled={disabled} onChange={set} /></section>
    <section className="forum-card"><EventModules value={value.modules} onChange={(modules) => set({ modules })} /></section>
    {children}
  </fieldset>;
}
