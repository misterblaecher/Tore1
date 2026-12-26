import { useCallback, useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { ArrowUpRight, Globe2 } from "lucide-react";
import { apiFetch, ApiError } from "@/lib/api";

type Lifecycle = { lifecycle: string; published: boolean };
type Props = { slug: string; canPublish: boolean; hideWhenPublished?: boolean; onChange?: () => void };

const idempotency = () => ({ "Idempotency-Key": crypto.randomUUID() });

/** Une structure naît privée : c'est ici qu'on la rend visible, ou qu'on la masque. */
export default function StructurePublication({ slug, canPublish, hideWhenPublished = false, onChange }: Props) {
  const [state, setState] = useState<Lifecycle | null>(null);
  const [showContent, setShowContent] = useState(true);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const base = `/forum/structures/${encodeURIComponent(slug)}`;

  const load = useCallback(async () => {
    try { setState(await apiFetch<Lifecycle>(`${base}/lifecycle`)); } catch { setState(null); }
  }, [base]);
  useEffect(() => { void load(); }, [load]);

  async function change(publish: boolean) {
    setBusy(true); setError(null);
    try {
      if (publish && showContent) {
        await apiFetch(`${base}/visibility`, { method: "PATCH", headers: idempotency(), body: JSON.stringify({ description: "PUBLIC", events: "PUBLIC" }) });
      }
      await apiFetch(`${base}/${publish ? "publish" : "unpublish"}`, {
        method: "POST", headers: idempotency(),
        body: JSON.stringify({ reason: publish ? "Publication depuis le Forum" : "Dépublication depuis le Forum" }),
      });
      await load();
      onChange?.();
    } catch (reason) {
      setError(reason instanceof ApiError && reason.status === 403
        ? "Votre rôle ne permet pas de publier cette structure."
        : "L’action n’a pas abouti. Réessayez dans un instant.");
    } finally { setBusy(false); }
  }

  if (!state || (state.published && hideWhenPublished)) return null;
  const closed = state.lifecycle === "SUSPENDED" || state.lifecycle === "ARCHIVED";

  return <section className="forum-card" aria-label="Publication" style={{ marginBottom: 18 }}>
    <div className="forum-section-title"><div><span className="forum-eyebrow">Page publique</span><h2>{state.published ? "Votre page est publiée" : "Votre page n’est pas encore publiée"}</h2></div><Globe2 size={20} /></div>
    <p className="forum-muted">{state.published
      ? "Tout le monde peut la voir sur le Forum et dans l’application."
      : closed ? "Cette structure est suspendue ou archivée : elle ne peut pas être publiée."
      : "Pour l’instant, seuls les membres voient cette structure. Publiez-la pour qu’elle apparaisse dans l’annuaire du Forum et dans l’application."}</p>
    {error ? <div className="forum-alert" role="alert">{error}</div> : null}
    {!state.published && canPublish && !closed ? <>
      <label style={{ display: "flex", gap: 8, alignItems: "center", margin: "12px 0" }}><input type="checkbox" checked={showContent} onChange={(event) => setShowContent(event.target.checked)} /> Afficher aussi la description et les soirées publiées</label>
      <button type="button" className="forum-button forum-button--primary" disabled={busy} onClick={() => void change(true)}>{busy ? "Publication…" : "Publier la structure"}</button>
    </> : null}
    {!state.published && !canPublish ? <p className="forum-muted">Demandez à un responsable de la structure de la publier.</p> : null}
    {state.published ? <div className="forum-inline" style={{ marginTop: 12 }}>
      <Link className="forum-button forum-button--ghost" to={`/forum/structures/${slug}`}>Voir la page <ArrowUpRight size={14} /></Link>
      {canPublish ? <button type="button" className="forum-button forum-button--ghost" disabled={busy} onClick={() => void change(false)}>Dépublier</button> : null}
    </div> : null}
  </section>;
}
