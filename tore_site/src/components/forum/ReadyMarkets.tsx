import { FormEvent, useState } from "react";
import { useStructureWrite } from "@/hooks/use-structure-resource";
import { marketDate, marketError, Suggestion, SuggestionList } from "@/lib/polymarket";

/** Votes dont TORÈ calcule le résultat : on coche, on ajuste, on ouvre. */
export function ReadyMarkets({ path, data, onOpened }: { path: string; data: SuggestionList; onOpened: () => void }) {
  const { busy, error, write } = useStructureWrite();
  // Seuil choisi pour chaque vote coché ; il ne change plus si la liste se rafraîchit.
  const [picked, setPicked] = useState<Record<string, string>>({}); const [opened, setOpened] = useState(0);
  const available = data.items.filter((item) => !item.alreadyOpen);
  const selected = available.filter((item) => item.key in picked);
  const full = selected.length >= data.maxPerRequest;
  const problem = selected.find((item) => { const value = Number(picked[item.key]); return !Number.isInteger(value) || value <= item.current || value > 100000; });
  const toggle = (item: Suggestion) => { setOpened(0); setPicked((old) => { const next = { ...old }; if (item.key in next) delete next[item.key]; else next[item.key] = String(item.threshold); return next; }); };
  async function submit(event: FormEvent) {
    event.preventDefault();
    if (!selected.length || problem) return;
    const saved = await write(`${path}/suggestions`, "POST", { items: selected.map((item) => ({ key: item.key, threshold: Number(picked[item.key]) })) });
    if (saved) { setOpened(selected.length); setPicked({}); }
    onOpened();
  }
  if (!data.items.length) return <p className="forum-muted">La soirée est terminée ou presque : il n’y a plus de vote automatique à proposer.</p>;
  return <form className="forum-ready" noValidate onSubmit={(event) => void submit(event)}>
    <p className="forum-muted">TORÈ compte et donne le résultat tout seul. Les seuils suivent la taille de votre soirée.</p>
    {[...new Set(data.items.map((item) => item.category))].map((category) => <fieldset key={category} disabled={busy}><legend>{category}</legend>
      {data.items.filter((item) => item.category === category).map((item) => { const on = !item.alreadyOpen && item.key in picked; const value = picked[item.key] ?? String(item.threshold); return <div className="forum-ready__row" key={item.key}>
        <label><input type="checkbox" checked={on} disabled={item.alreadyOpen || (!on && full)} onChange={() => toggle(item)} /><span>{item.template.replace("{n}", value || "…")}<small>{item.alreadyOpen ? "Déjà ouvert" : `Clôture ${item.closesLabel}, ${marketDate(item.closesAt)}`}{!item.alreadyOpen && item.current ? ` · déjà ${item.current}` : ""}</small></span></label>
        {on && item.editable ? <input type="number" min={item.current + 1} max={100000} step={1} value={value} aria-label={`Seuil : ${item.template.replace("{n}", "…")}`} onChange={(event) => setPicked({ ...picked, [item.key]: event.target.value })} /> : null}
      </div>; })}</fieldset>)}
    {problem ? <p className="forum-danger" role="alert">Le seuil doit dépasser {problem.current} pour « {problem.template.replace("{n}", "…")} »</p> : null}
    {error ? <div className="forum-alert" role="alert">{marketError(error)}</div> : null}
    {opened ? <p role="status">{opened > 1 ? `${opened} votes sont ouverts.` : "Le vote est ouvert."}</p> : null}
    <button className="forum-button forum-button--primary" disabled={busy || !selected.length || Boolean(problem)}>{busy ? "Ouverture…" : selected.length > 1 ? `Ouvrir ${selected.length} votes` : selected.length ? "Ouvrir ce vote" : "Cochez des votes"}</button>
    {full ? <p className="forum-muted">{data.maxPerRequest} votes à la fois au maximum.</p> : null}
  </form>;
}
