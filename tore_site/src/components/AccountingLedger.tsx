import { useState, type FormEvent } from "react";
import { Lock, LockOpen } from "lucide-react";
import { ApiError } from "@/lib/api";
import { publicWebUrl } from "@/lib/structure-portal";
import { useStructureResource, useStructureWrite } from "@/hooks/use-structure-resource";

type Budget = { id: number; name: string; period: string; status: "COLLECTING" | "REVIEW" | "REVIEWED" | "LOCKED" };
type Entry = { id: number; budgetId?: number | null; category: string; entryType: "INCOME" | "EXPENSE" | "FORECAST"; amountCents: number; entryDate: string; notes?: string | null; attachmentUrl?: string | null };

const statusLabels = { COLLECTING: "En cours", REVIEW: "À vérifier", REVIEWED: "Vérifié", LOCKED: "Verrouillé" } as const;
const nextStep = { COLLECTING: ["REVIEW", "Demander la vérification"], REVIEW: ["REVIEWED", "Marquer vérifié"], REVIEWED: ["LOCKED", "Verrouiller"], LOCKED: ["COLLECTING", "Rouvrir"] } as const;
const typeLabels = { INCOME: "Recette", EXPENSE: "Dépense", FORECAST: "Prévision" } as const;

/** « 12,50 » → 1250 centimes ; null si ce n'est pas un montant. */
export function parseEuros(raw: string): number | null {
  const text = raw.trim().replace(/\s/g, "").replace(",", ".");
  return /^\d{1,7}(\.\d{1,2})?$/.test(text) ? Math.round(Number(text) * 100) : null;
}
function money(cents: number) { return `${(cents / 100).toLocaleString("fr-BE", { minimumFractionDigits: 2 })} €`; }
function message(error: unknown) {
  if (error instanceof ApiError && error.status === 403) return "Votre rôle ne permet pas cette action.";
  if (error instanceof ApiError && error.status === 409) return "Ce budget est verrouillé.";
  return "Action impossible. Réessayez.";
}

/** Budgets, écritures et verrouillage après vérification. */
export default function AccountingLedger({ slug }: { slug: string }) {
  const path = `/forum/structures/${encodeURIComponent(slug)}/accounting`;
  const { data, error, loading, reload } = useStructureResource<{ budgets: Budget[]; entries: Entry[] }>(path);
  const { busy, error: writeError, write } = useStructureWrite();
  const [budgetName, setBudgetName] = useState("");
  const [form, setForm] = useState({ entryType: "EXPENSE", category: "", amount: "", budgetId: "", notes: "", attachment: "" });
  const [problem, setProblem] = useState("");

  async function addBudget(event: FormEvent) {
    event.preventDefault();
    if (await write(`${path}/budgets`, "POST", { name: budgetName })) { setBudgetName(""); reload(); }
  }
  async function addEntry(event: FormEvent) {
    event.preventDefault(); setProblem("");
    const amount = parseEuros(form.amount);
    if (amount === null) { setProblem("Montant invalide. Exemple : 12,50"); return; }
    const saved = await write(`${path}/entries`, "POST", { entry_type: form.entryType, category: form.category, amount_cents: amount, budget_id: form.budgetId ? Number(form.budgetId) : null, notes: form.notes || null, attachment_url: form.attachment || null });
    if (saved) { setForm({ ...form, category: "", amount: "", notes: "", attachment: "" }); reload(); }
  }
  async function advance(budget: Budget) {
    const [status, label] = nextStep[budget.status];
    const needsReason = status === "LOCKED" || budget.status === "LOCKED";
    const reason = needsReason ? window.prompt(`${label} « ${budget.name} » : quelle est la raison ? (5 lettres minimum)`) : label;
    if (reason === null) return;
    if (needsReason && reason.trim().length < 5) { setProblem("Indiquez une raison d’au moins 5 lettres."); return; }
    setProblem("");
    if (await write(`${path}/budgets/${budget.id}/lifecycle?status=${status}&reason=${encodeURIComponent(reason)}`, "POST")) reload();
  }

  if (loading) return <div className="forum-empty">Chargement des écritures…</div>;
  if (error || !data) return <div className="forum-alert" role="alert">Impossible de charger les écritures.</div>;
  const openBudgets = data.budgets.filter((budget) => budget.status !== "LOCKED");
  return <>
    {problem || writeError ? <div className="forum-alert" role="alert" style={{ marginTop: 18 }}>{problem || message(writeError)}</div> : null}
    <div className="forum-grid-2" style={{ marginTop: 18 }}>
      <section className="forum-card"><h2>Budgets</h2>
        <div className="forum-list">{data.budgets.map((budget) => <div className="forum-row" key={budget.id}><div><strong>{budget.name}</strong><p>{statusLabels[budget.status]}</p></div><button className="forum-button forum-button--ghost" disabled={busy} onClick={() => void advance(budget)}>{budget.status === "LOCKED" ? <LockOpen size={14} /> : budget.status === "REVIEWED" ? <Lock size={14} /> : null} {nextStep[budget.status][1]}</button></div>)}</div>
        <form className="forum-form" style={{ marginTop: 12 }} onSubmit={(event) => void addBudget(event)}><label>Nouveau budget<input required minLength={2} maxLength={180} value={budgetName} onChange={(event) => setBudgetName(event.target.value)} placeholder="Année 2026-2027" /></label><button className="forum-button forum-button--ghost" disabled={busy}>Créer</button></form>
      </section>
      <section className="forum-card"><h2>Nouvelle écriture</h2>
        <form className="forum-form" onSubmit={(event) => void addEntry(event)}>
          <label>Type<select value={form.entryType} onChange={(event) => setForm({ ...form, entryType: event.target.value })}>{Object.entries(typeLabels).map(([key, label]) => <option key={key} value={key}>{label}</option>)}</select></label>
          <label>Catégorie<input required maxLength={120} value={form.category} onChange={(event) => setForm({ ...form, category: event.target.value })} placeholder="Sono, bar, salle…" /></label>
          <label>Montant en euros<input required inputMode="decimal" value={form.amount} onChange={(event) => setForm({ ...form, amount: event.target.value })} placeholder="12,50" /></label>
          <label>Budget<select value={form.budgetId} onChange={(event) => setForm({ ...form, budgetId: event.target.value })}><option value="">Aucun</option>{openBudgets.map((budget) => <option key={budget.id} value={budget.id}>{budget.name}</option>)}</select></label>
          <label>Note<input maxLength={500} value={form.notes} onChange={(event) => setForm({ ...form, notes: event.target.value })} /></label>
          <label>Lien vers le justificatif<input type="url" maxLength={1000} value={form.attachment} onChange={(event) => setForm({ ...form, attachment: event.target.value })} placeholder="https://…" /></label>
          <button className="forum-button forum-button--primary" disabled={busy}>Ajouter</button>
        </form>
      </section>
    </div>
    <section className="forum-card" style={{ marginTop: 18 }}><h2>Écritures</h2>{data.entries.length ? <div className="forum-list">{data.entries.map((entry) => { const proof = publicWebUrl(entry.attachmentUrl); return <div className="forum-row" key={entry.id}><div><strong>{entry.category}</strong><p>{new Date(entry.entryDate).toLocaleDateString("fr-BE")} · {typeLabels[entry.entryType]}{entry.notes ? ` · ${entry.notes}` : ""}{proof ? <> · <a href={proof} target="_blank" rel="noreferrer">justificatif</a></> : null}</p></div><strong>{entry.entryType === "EXPENSE" ? "−" : ""}{money(entry.amountCents)}</strong></div>; })}</div> : <div className="forum-empty">Aucune écriture.</div>}</section>
  </>;
}
