import { useState, type FormEvent } from "react";
import { Gift, TicketCheck } from "lucide-react";
import { ApiError } from "@/lib/api";
import { useStructureResource, useStructureWrite } from "@/hooks/use-structure-resource";

type Perk = { id: number; title: string; description?: string | null; minLevel: number; remaining?: number | null; isActive: boolean };

function reasonOf(error: unknown) {
  if (error instanceof ApiError && error.status === 404) return "Code inconnu ou offert par quelqu’un d’autre.";
  if (error instanceof ApiError && error.status === 409) return "Ce code a déjà servi.";
  return "Action impossible. Réessayez.";
}

/** Avantages non financiers offerts aux participants selon leur niveau. */
export default function StructurePerks({ slug }: { slug: string }) {
  const path = `/forum/structures/${encodeURIComponent(slug)}/perks`;
  const { data, error, loading, reload } = useStructureResource<{ items: Perk[] }>(path);
  const { busy, error: writeError, write } = useStructureWrite();
  const [title, setTitle] = useState("");
  const [description, setDescription] = useState("");
  const [minLevel, setMinLevel] = useState("1");
  const [stock, setStock] = useState("");
  const [code, setCode] = useState("");
  const [redeemed, setRedeemed] = useState("");

  async function create(event: FormEvent) {
    event.preventDefault();
    const saved = await write(path, "POST", { title, description, minLevel: Number(minLevel), stock: stock ? Number(stock) : null });
    if (saved) { setTitle(""); setDescription(""); setStock(""); reload(); }
  }
  async function redeem(event: FormEvent) {
    event.preventDefault(); setRedeemed("");
    const result = await write<{ title: string }>(`${path}/redeem`, "POST", { code });
    if (result) { setRedeemed(`Code valable : ${result.title}`); setCode(""); }
  }

  return <>
    {writeError ? <div className="forum-alert" role="alert">{reasonOf(writeError)}</div> : null}
    <div className="forum-grid-2">
      <section className="forum-card"><div className="forum-section-title"><div><span className="forum-eyebrow">À l’entrée</span><h2>Valider un code</h2></div><TicketCheck size={20} /></div>
        <form className="forum-form" onSubmit={(event) => void redeem(event)}><label>Code montré par la personne<input required minLength={6} maxLength={16} value={code} onChange={(event) => setCode(event.target.value.toUpperCase())} autoComplete="off" /></label><button className="forum-button forum-button--primary" disabled={busy}>Valider</button>{redeemed ? <p role="status">{redeemed}</p> : null}</form>
      </section>
      <section className="forum-card"><div className="forum-section-title"><div><span className="forum-eyebrow">Récompenser</span><h2>Nouvel avantage</h2></div><Gift size={20} /></div>
        <form className="forum-form" onSubmit={(event) => void create(event)}>
          <label>Titre<input required minLength={3} maxLength={120} value={title} onChange={(event) => setTitle(event.target.value)} placeholder="Entrée prioritaire" /></label>
          <label>Détail (facultatif)<textarea maxLength={500} value={description} onChange={(event) => setDescription(event.target.value)} /></label>
          <label>Niveau minimum<input required type="number" min={1} max={50} value={minLevel} onChange={(event) => setMinLevel(event.target.value)} /></label>
          <label>Quantité (vide = illimité)<input type="number" min={1} value={stock} onChange={(event) => setStock(event.target.value)} /></label>
          <button className="forum-button forum-button--primary" disabled={busy}>Publier dans l’app</button>
        </form>
      </section>
    </div>
    <section className="forum-card" style={{ marginTop: 18 }}><h2>Avantages publiés</h2>
      {loading ? <div className="forum-empty">Chargement…</div> : error || !data ? <div className="forum-alert" role="alert">Impossible de charger les avantages.</div> : data.items.length ? <div className="forum-list">{data.items.map((perk) => <div className="forum-row" key={perk.id}><div><strong>{perk.title}</strong><p>Niveau {perk.minLevel} · {perk.remaining == null ? "illimité" : `${perk.remaining} restants`}</p></div>{perk.isActive ? <button className="forum-button forum-button--ghost" disabled={busy} onClick={() => void write(`${path}/${perk.id}`, "DELETE").then((ok) => { if (ok) reload(); })}>Retirer</button> : <span className="forum-badge">Retiré</span>}</div>)}</div> : <div className="forum-empty">Aucun avantage pour l’instant.</div>}
    </section>
  </>;
}
