import { FormEvent, useState } from "react";
import { Link } from "react-router-dom";
import { DateTimeField } from "@/components/forum/DateTimeFields";
import { MarketList } from "@/components/forum/MarketList";
import { ReadyMarkets } from "@/components/forum/ReadyMarkets";
import { useLiveResource } from "@/hooks/use-live-resource";
import { useStructureWrite } from "@/hooks/use-structure-resource";
import { managerPath, moduleOn } from "@/lib/event-manager";
import { ApiError } from "@/lib/api";
import { parseApiDate } from "@/lib/api-date";
import { addDays, localInput } from "@/lib/date-choices";
import { Market, marketError, MarketSettings, SuggestionList } from "@/lib/polymarket";

type ManagedEvent = { id: number; name: string; modulesOn?: Record<string, boolean> };
type Kind = "automatic" | "objective" | "subjective";
const KINDS: Record<Kind, [string, string]> = {
  automatic: ["Automatique", "TORÈ compte et donne le résultat tout seul."],
  objective: ["Vérifiable", "Vous donnez le résultat, sur un fait précis."],
  subjective: ["Avis", "Vous tranchez : vous ne pourrez pas y participer."],
};

/** Choix d'une soirée de la structure, puis gestion de ses marchés. */
export function MarketManager({ slug, eventId, onSelect }: { slug: string; eventId: number | null; onSelect: (id: number) => void }) {
  const { data, error } = useLiveResource<{ items: ManagedEvent[] }>(`/forum/structures/${encodeURIComponent(slug)}/event-manager`);
  if (!data) return error ? <div className="forum-alert" role="alert">Impossible de charger vos soirées.</div> : <div className="forum-empty">Chargement des soirées…</div>;
  const events = [...data.items].reverse();
  if (!events.length) return <div className="forum-empty">Créez d’abord une soirée. <Link to={`${managerPath(slug)}/new`}>Créer une soirée</Link></div>;
  const selected = events.find((event) => event.id === eventId) ?? events.find((event) => moduleOn(event.modulesOn ?? {}, "polymarket")) ?? events[0];
  return <>
    <div className="forum-form forum-market-picker"><label>Soirée<select value={selected.id} onChange={(event) => onSelect(Number(event.target.value))}>{events.map((event) => <option key={event.id} value={event.id}>{event.name}</option>)}</select></label></div>
    <EventMarkets key={selected.id} slug={slug} eventId={selected.id} />
  </>;
}

function EventMarkets({ slug, eventId }: { slug: string; eventId: number }) {
  const path = `/events/${eventId}/polymarket`;
  const markets = useLiveResource<{ items: Market[] }>(path);
  const settings = useLiveResource<MarketSettings>(`${path}/settings`);
  const ready = useLiveResource<SuggestionList>(settings.data?.canManage && !settings.data.isEnded ? `${path}/suggestions` : null);
  const refresh = () => { markets.reload(); ready.reload(); };
  const toggle = useStructureWrite(); const [custom, setCustom] = useState(false);
  if (markets.error instanceof ApiError && markets.error.message.includes("module_off")) return <section className="forum-card">
    <h2>Le Polymarket est désactivé pour cette soirée</h2><p className="forum-muted">Cochez « Polymarket » dans les options de la soirée, puis enregistrez.</p>
    <Link className="forum-button forum-button--primary" style={{ marginTop: 14 }} to={managerPath(slug, eventId)}>Modifier la soirée</Link>
  </section>;
  return <div className="forum-grid-2">
    <section className="forum-card"><h2>Marchés de la soirée</h2>
      {markets.error ? <div className="forum-alert" role="alert">{marketError(markets.error)}</div> : null}
      {markets.data?.items.length ? <MarketList items={markets.data.items} /> : markets.data ? <div className="forum-empty">Aucun vote pour l’instant.</div> : markets.loading ? <div className="forum-empty">Chargement des marchés…</div> : null}
    </section>
    {settings.data?.canManage && settings.data.isEnded ? <section className="forum-card">
      <h2>Soirée terminée</h2><p className="forum-muted">Vous ne pouvez plus ouvrir de vote. Ouvrez un marché de la liste pour donner son résultat ou l’annuler.</p>
    </section> : settings.data?.canManage ? <section className="forum-card">
      <h2>Nouveaux votes</h2>
      <div className="forum-chips" role="group" aria-label="Type de vote" style={{ marginBottom: 16 }}><button type="button" aria-pressed={!custom} onClick={() => setCustom(false)}>Votes prêts</button><button type="button" aria-pressed={custom} onClick={() => setCustom(true)}>Ma question</button></div>
      {custom ? <CreateMarket path={path} metrics={settings.data.metrics} event={ready.data?.event} onCreated={refresh} />
        : ready.data ? <ReadyMarkets path={path} data={ready.data} onOpened={refresh} />
        : ready.error ? <div className="forum-alert" role="alert">{marketError(ready.error)}</div> : <div className="forum-empty">Chargement des votes…</div>}
      <hr className="forum-market-separator" />
      {toggle.error ? <div className="forum-alert" role="alert">{marketError(toggle.error)}</div> : null}
      <div className="forum-form"><label><input type="checkbox" checked={settings.data.staffCanPlay} disabled={toggle.busy} onChange={(event) => void toggle.write(`${path}/settings`, "PUT", { staffCanPlay: event.target.checked }).then((ok) => { if (ok) settings.reload(); })} />L’équipe de la soirée peut participer</label></div>
    </section> : settings.data ? <section className="forum-card"><p className="forum-muted">La création de marchés est réservée aux responsables de la soirée.</p></section>
      : settings.error ? <div className="forum-alert" role="alert">{marketError(settings.error)}</div> : null}
  </div>;
}

function CreateMarket({ path, metrics, event: party, onCreated }: { path: string; metrics: MarketSettings["metrics"]; event?: SuggestionList["event"]; onCreated: () => void }) {
  const { busy, error, write } = useStructureWrite();
  const [question, setQuestion] = useState(""); const [kind, setKind] = useState<Kind>("automatic");
  const [metric, setMetric] = useState(metrics[0]?.key ?? "entries"); const [threshold, setThreshold] = useState("100");
  const [rules, setRules] = useState(""); const [closesAt, setClosesAt] = useState(""); const [problem, setProblem] = useState(""); const [created, setCreated] = useState(false);
  async function submit(event: FormEvent) {
    event.preventDefault(); setCreated(false);
    if (!closesAt) { setProblem("Choisissez la fin des Picks."); return; }
    if (new Date(closesAt) <= new Date()) { setProblem("La clôture doit être dans le futur."); return; }
    setProblem("");
    const result = await write(path, "POST", {
      question: question.trim(), type: kind === "subjective" ? "subjective" : "objective", resolvesAt: new Date(closesAt).toISOString(),
      ...(kind === "automatic" ? { rule: { metric, threshold: Number(threshold) } } : { rules: rules.trim() }),
    });
    if (result) { setQuestion(""); setRules(""); setCreated(true); onCreated(); }
  }
  return <form className="forum-form" onSubmit={(event) => void submit(event)}>
    <label>Question (réponse OUI ou NON)<input required minLength={6} maxLength={160} value={question} onChange={(event) => setQuestion(event.target.value)} placeholder="Plus de 200 entrées ce soir ?" /></label>
    <label>Résultat<select value={kind} onChange={(event) => setKind(event.target.value as Kind)}>{Object.entries(KINDS).map(([key, [label]]) => <option key={key} value={key}>{label}</option>)}</select></label>
    <p className="forum-muted">{KINDS[kind][1]}</p>
    {kind === "automatic" ? <>
      <label>Ce que TORÈ compte<select value={metric} onChange={(event) => setMetric(event.target.value)}>{metrics.map((item) => <option key={item.key} value={item.key}>{item.label.charAt(0).toUpperCase() + item.label.slice(1)}</option>)}</select></label>
      <label>OUI à partir de<input required type="number" min={1} max={100000} step={1} value={threshold} onChange={(event) => setThreshold(event.target.value)} /></label>
    </> : <label>Comment le résultat est-il décidé ?<textarea required minLength={10} maxLength={1000} value={rules} onChange={(event) => setRules(event.target.value)} /></label>}
    <ClosingField value={closesAt} party={party} onChange={setClosesAt} />
    {problem || error ? <div className="forum-alert" role="alert">{problem || marketError(error)}</div> : null}
    {created ? <p role="status">Le marché est ouvert.</p> : null}
    <button className="forum-button forum-button--primary" disabled={busy}>{busy ? "Création…" : "Ouvrir le marché"}</button>
  </form>;
}

/** Les moments utiles en un clic ; le calendrier reste là pour le reste. */
function ClosingField({ value, party, onChange }: { value: string; party?: SuggestionList["event"]; onChange: (value: string) => void }) {
  const [opened] = useState(() => new Date());
  const after = (hours: number) => new Date(opened.getTime() + hours * 3_600_000);
  const start = party ? parseApiDate(party.startsAt) : null; const end = party ? parseApiDate(party.endsAt) : null;
  const choices: [string, Date][] = [["Dans 1 h", after(1)], ["Dans 2 h", after(2)]];
  if (start) choices.push(["Début de soirée", start]);
  const midnight = start ? addDays(start, 1) : null;
  if (midnight && end && midnight < end) choices.push(["Minuit", midnight]);
  if (end) choices.push(["Fin de soirée", end]);
  return <div className="forum-form"><DateTimeField label="Fin des Picks" min={localInput(opened).split("T")[0]} value={value} onChange={onChange} />
    <div className="forum-chips" role="group" aria-label="Raccourcis de clôture">{choices.filter(([, date]) => date > new Date()).map(([label, date]) => <button type="button" key={label} aria-pressed={value === localInput(date)} onClick={() => onChange(localInput(date))}>{label}</button>)}</div>
  </div>;
}
