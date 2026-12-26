import { useState } from "react";
import { Flag } from "lucide-react";
import { apiFetch, ApiError } from "@/lib/api";
import { getToken } from "@/lib/auth";
import { useStructureResource, useStructureWrite } from "@/hooks/use-structure-resource";

const reasons = {
  PRIVACY: "Photo ou info sans accord",
  HARASSMENT: "Harcèlement ou humiliation",
  HATE: "Propos haineux",
  SEXUAL: "Contenu sexuel",
  VIOLENCE: "Violence",
  SPAM: "Spam ou arnaque",
  OTHER: "Autre",
} as const;
const targets: Record<string, string> = { STRUCTURE: "La page", ALBUM: "Un album", PHOTO: "Une photo", PAGE: "Une page folklore", POST: "Une publication", DISCUSSION: "Une discussion", EVENT: "Un événement" };
type Report = { id: number; targetType: string; targetId: number; reason: keyof typeof reasons; details?: string | null; status: "OPEN" | "RESOLVED" | "DISMISSED"; note?: string | null; createdAt: string };

function base(slug: string) { return `/forum/structures/${encodeURIComponent(slug)}/reports`; }

/** File des signalements, pour les responsables de la structure. */
export function StructureReports({ slug }: { slug: string }) {
  const { data, error, loading, reload } = useStructureResource<{ items: Report[] }>(base(slug));
  const { busy, error: writeError, write } = useStructureWrite();
  async function update(report: Report, status: Report["status"]) {
    const note = window.prompt(status === "RESOLVED" ? "Qu’avez-vous fait ? (facultatif)" : "Pourquoi classer ce signalement ? (facultatif)");
    if (note === null) return;
    if (await write(`${base(slug)}/${report.id}`, "PATCH", { status, note })) reload();
  }
  if (loading) return <div className="forum-empty">Chargement des signalements…</div>;
  if (error || !data) return <div className="forum-alert" role="alert">Impossible de charger les signalements.</div>;
  const open = data.items.filter((item) => item.status === "OPEN");
  const closed = data.items.filter((item) => item.status !== "OPEN");
  return <section className="forum-card">
    <div className="forum-section-title"><div><span className="forum-eyebrow">Modération</span><h2>{open.length} à traiter</h2></div><Flag size={20} /></div>
    <p className="forum-muted">La personne qui signale reste anonyme. L’équipe TORÈ voit aussi ces signalements.</p>
    {writeError ? <div className="forum-alert" role="alert">Action impossible. Réessayez.</div> : null}
    {open.length ? <div className="forum-list">{open.map((item) => <div className="forum-row" key={item.id}>
      <div><strong>{reasons[item.reason] ?? item.reason}</strong><p>{targets[item.targetType] ?? item.targetType} n° {item.targetId} · {new Date(`${item.createdAt}Z`).toLocaleDateString("fr-BE")}</p>{item.details ? <p>{item.details}</p> : null}</div>
      <div className="forum-inline"><button className="forum-button forum-button--primary" disabled={busy} onClick={() => void update(item, "RESOLVED")}>Traité</button><button className="forum-button forum-button--ghost" disabled={busy} onClick={() => void update(item, "DISMISSED")}>Sans suite</button></div>
    </div>)}</div> : <div className="forum-empty">Rien à traiter.</div>}
    {closed.length ? <><h3>Déjà traités</h3><div className="forum-list">{closed.map((item) => <div className="forum-row" key={item.id}><div><strong>{reasons[item.reason] ?? item.reason}</strong><p>{item.note || "Sans note"}</p></div><span className="forum-badge">{item.status === "RESOLVED" ? "Traité" : "Sans suite"}</span></div>)}</div></> : null}
  </section>;
}

/** Bouton « Signaler » d'une page publique. */
export function ReportButton({ slug, targetType, targetId }: { slug: string; targetType: keyof typeof targets; targetId?: number }) {
  const [open, setOpen] = useState(false);
  const [state, setState] = useState<"idle" | "sending" | "sent">("idle");
  const [error, setError] = useState("");
  const [reason, setReason] = useState<keyof typeof reasons>("PRIVACY");
  const [details, setDetails] = useState("");
  async function send() {
    setState("sending"); setError("");
    try {
      await apiFetch(base(slug), { method: "POST", body: JSON.stringify({ targetType, targetId, reason, details: details.trim() || null }) });
      setState("sent");
    } catch (failure) {
      setState("idle");
      setError(failure instanceof ApiError && failure.status === 401 ? "Connectez-vous pour signaler." : "Envoi impossible. Réessayez.");
    }
  }
  if (state === "sent") return <p className="forum-muted" role="status">Merci, c’est signalé.</p>;
  if (!open) return <button type="button" className="forum-button forum-button--ghost" onClick={() => { setOpen(true); if (!getToken()) setError("Connectez-vous pour signaler."); }}><Flag size={14} /> Signaler</button>;
  return <form className="forum-form forum-card" onSubmit={(event) => { event.preventDefault(); void send(); }}>
    <label>Motif<select value={reason} onChange={(event) => setReason(event.target.value as keyof typeof reasons)}>{Object.entries(reasons).map(([key, label]) => <option key={key} value={key}>{label}</option>)}</select></label>
    <label>Précisions (facultatif)<textarea maxLength={1000} value={details} onChange={(event) => setDetails(event.target.value)} /></label>
    {error ? <div className="forum-alert" role="alert">{error}</div> : null}
    <div className="forum-inline"><button className="forum-button forum-button--primary" disabled={state === "sending"}>Envoyer</button><button type="button" className="forum-button forum-button--ghost" onClick={() => setOpen(false)}>Annuler</button></div>
  </form>;
}
