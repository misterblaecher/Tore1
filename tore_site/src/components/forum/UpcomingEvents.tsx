import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { ArrowRight, CalendarDays } from "lucide-react";
import { apiFetch } from "@/lib/api";
import { parseApiDate } from "@/lib/api-date";
import { forumEventPath } from "@/lib/app-links";

type PublicEvent = { id: number; name: string; starts_at: string; venue?: string | null; city?: string | null; host?: { name?: string | null } | null };

const dateFormat = new Intl.DateTimeFormat("fr-BE", { dateStyle: "medium", timeStyle: "short" });

/** Toutes les soirées publiques, qu'elles viennent de l'application ou du Forum. */
export function UpcomingEvents() {
  const [events, setEvents] = useState<PublicEvent[] | null>(null);
  const [failed, setFailed] = useState(false);

  useEffect(() => {
    let active = true;
    const load = () => {
      if (document.visibilityState === "hidden") return;
      void apiFetch<PublicEvent[]>("/events?limit=8")
        .then((data) => { if (active) { setEvents(Array.isArray(data) ? data : []); setFailed(false); } })
        .catch(() => { if (active) setFailed(true); });
    };
    load();
    const timer = window.setInterval(load, 30_000);
    window.addEventListener("focus", load);
    return () => { active = false; window.clearInterval(timer); window.removeEventListener("focus", load); };
  }, []);

  return <section className="forum-card" aria-label="Prochaines soirées" style={{ marginBottom: 22 }}>
    <div className="forum-section-title"><div><span className="forum-eyebrow">Application & Forum</span><h2>Prochaines soirées</h2></div><CalendarDays size={20} /></div>
    <div className="forum-list">
      {events?.map((event) => <Link className="forum-row" key={event.id} to={forumEventPath(event)}>
        <div><strong>{event.name}</strong><p>{[dateFormat.format(parseApiDate(event.starts_at)), event.venue || event.city, event.host?.name].filter(Boolean).join(" · ")}</p></div><ArrowRight size={16} />
      </Link>)}
      {!events?.length ? <div className="forum-empty">{events ? "Aucune soirée publique à venir." : failed ? "Les soirées sont momentanément indisponibles." : "Chargement des soirées…"}</div> : null}
    </div>
  </section>;
}
