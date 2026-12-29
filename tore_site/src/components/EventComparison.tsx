import { useStructureResource } from "@/hooks/use-structure-resource";

type Row = { id: number; name: string; startsAt: string; participants: number; entries: number; orders: number; revenueCents: number | null; costsCents: number | null; resultCents: number | null };

function money(value: number | null) { return value == null ? "Privé" : `${(value / 100).toLocaleString("fr-BE", { minimumFractionDigits: 2 })} €`; }

/** Les dernières soirées côte à côte. */
export default function EventComparison({ slug }: { slug: string }) {
  const { data, error, loading } = useStructureResource<{ canReadFinance: boolean; items: Row[] }>(`/forum/structures/${encodeURIComponent(slug)}/stats/events`);
  if (loading) return <div className="forum-empty">Chargement de la comparaison…</div>;
  if (error || !data) return <div className="forum-alert" role="alert">Comparaison indisponible.</div>;
  if (!data.items.length) return null;
  const most = Math.max(1, ...data.items.map((row) => row.entries));
  return <section className="forum-card" style={{ marginTop: 18 }}>
    <span className="forum-eyebrow">Comparaison</span><h2>Vos dernières soirées</h2>
    <div style={{ overflowX: "auto" }}><table className="forum-compare">
      <thead><tr><th scope="col">Soirée</th><th scope="col">Inscrits dans l’app</th><th scope="col">Entrées à la porte</th><th scope="col">Commandes</th>{data.canReadFinance ? <><th scope="col">Recettes</th><th scope="col">Coûts</th><th scope="col">Résultat</th></> : null}</tr></thead>
      <tbody>{data.items.map((row) => <tr key={row.id}>
        <th scope="row">{row.name}<small>{new Date(`${row.startsAt}Z`).toLocaleDateString("fr-BE")}</small></th>
        <td>{row.participants}</td>
        <td><span className="forum-compare__bar" style={{ width: `${Math.round((row.entries / most) * 80)}px` }} aria-hidden /> {row.entries}</td>
        <td>{row.orders}</td>
        {data.canReadFinance ? <><td>{money(row.revenueCents)}</td><td>{money(row.costsCents)}</td><td><strong>{money(row.resultCents)}</strong></td></> : null}
      </tr>)}</tbody>
    </table></div>
  </section>;
}
