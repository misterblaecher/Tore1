import { useCallback, useEffect, useState, type FormEvent } from "react";
import { Megaphone } from "lucide-react";
import { apiFetch, ApiError } from "@/lib/api";
import { parseApiDate } from "@/lib/api-date";

type Post = { id: number; text: string; image_url?: string | null; pinned: boolean; author_name?: string | null; created_at: string };

const dateFormat = new Intl.DateTimeFormat("fr-BE", { dateStyle: "medium", timeStyle: "short" });
const idempotency = () => ({ "Idempotency-Key": crypto.randomUUID() });

/** Annonces de la structure : les mêmes que dans l'application. */
export default function StructureAnnouncements({ structureId, canManage }: { structureId: number; canManage: boolean }) {
  const [posts, setPosts] = useState<Post[] | null>(null);
  const [text, setText] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const base = `/orgas/${structureId}/posts`;

  const load = useCallback(async () => {
    try {
      const data = await apiFetch<{ items?: Post[] }>(base);
      setPosts(data.items ?? []);
      setError(null);
    } catch {
      setError("Les annonces sont momentanément indisponibles.");
    }
  }, [base]);
  useEffect(() => { void load(); }, [load]);

  async function run(path: string, body?: unknown) {
    setBusy(true);
    try {
      await apiFetch(path, { method: "POST", headers: idempotency(), body: body ? JSON.stringify(body) : undefined });
      await load();
      return true;
    } catch (reason) {
      setError(reason instanceof ApiError && reason.status === 403 ? "Votre rôle ne permet pas cette action." : "L’action n’a pas été enregistrée.");
      return false;
    } finally { setBusy(false); }
  }
  async function submit(event: FormEvent) {
    event.preventDefault();
    if (text.trim() && await run(base, { text: text.trim() })) setText("");
  }

  return <section className="forum-card" aria-label="Annonces" style={{ marginBottom: 18 }}>
    <div className="forum-section-title"><div><span className="forum-eyebrow">Visibles aussi dans l’application</span><h2>Annonces</h2></div><Megaphone size={20} /></div>
    {error ? <div className="forum-alert">{error}</div> : null}
    <form className="forum-form" onSubmit={submit} style={{ marginBottom: 12 }}>
      <label>Nouvelle annonce<textarea required maxLength={2000} value={text} onChange={(event) => setText(event.target.value)} /></label>
      <button className="forum-button forum-button--primary" type="submit" disabled={busy || !text.trim()}>Publier</button>
    </form>
    <div className="forum-list">
      {posts?.map((post) => <article className="forum-row" key={post.id}>
        <div><strong>{post.text}</strong><p>{post.pinned ? "Épinglée · " : ""}{post.author_name || "Membre TORÈ"} · {dateFormat.format(parseApiDate(post.created_at))}</p></div>
        {canManage ? <div className="forum-inline">
          {!post.pinned ? <button type="button" className="forum-button forum-button--ghost" disabled={busy} onClick={() => void run(`${base}/${post.id}/pin`)}>Épingler</button> : null}
          <button type="button" className="forum-button forum-button--ghost forum-danger" disabled={busy} onClick={() => void run(`${base}/${post.id}/delete`)}>Supprimer</button>
        </div> : null}
      </article>)}
      {posts && !posts.length ? <div className="forum-empty">Aucune annonce pour le moment.</div> : null}
    </div>
  </section>;
}
