import { Link, useOutletContext, useSearchParams } from "react-router-dom";
import { MarketList } from "@/components/forum/MarketList";
import { MarketManager } from "@/components/forum/MarketManager";
import { useLiveResource } from "@/hooks/use-live-resource";
import { getToken } from "@/lib/auth";
import { ForumNavigationContext } from "@/lib/forum-navigation";
import { credits, Market, marketError, marketPath, Position, sideLabel } from "@/lib/polymarket";
import "@/styles/forum.css";
import "@/styles/forum-polymarket.css";

type View = "live" | "resolved" | "picks" | "gestion";

export default function ForumPolymarketPage() {
  const context = useOutletContext<ForumNavigationContext | undefined>();
  const workspace = context?.workspace;
  const [params, setParams] = useSearchParams();
  const authenticated = Boolean(getToken());
  const views: [View, string][] = [["live", "En cours"], ["resolved", "Résolus"]];
  if (authenticated) views.push(["picks", "Mes Picks"]);
  if (authenticated && workspace?.canManage) views.push(["gestion", "Gérer"]);
  const view = views.find(([key]) => key === params.get("vue"))?.[0] ?? "live";
  // Un lien direct vers la gestion attend de savoir si la personne est responsable.
  const waiting = params.get("vue") === "gestion" && view !== "gestion" && context?.loading;
  const event = Number(params.get("soiree")) || null;
  return <main className="forum-main">
    <div className="forum-main__head"><div><h1>Polymarket</h1><p>Répondez OUI ou NON aux questions des soirées, avec vos crédits TORÈ.</p></div>
      {authenticated ? null : <Link className="forum-button forum-button--primary" to="/forum/login" state={{ from: "/forum/polymarket" }}>Se connecter pour participer</Link>}</div>
    <div className="forum-market-tabs" role="group" aria-label="Afficher">{views.map(([key, label]) => <button key={key} type="button" className={`forum-button forum-button--ghost ${view === key ? "is-active" : ""}`} aria-pressed={view === key} onClick={() => setParams(key === "live" ? {} : { vue: key })}>{label}</button>)}</div>
    {waiting ? <div className="forum-empty">Chargement…</div>
      : view === "picks" ? <MyPicks />
      : view === "gestion" && workspace ? <MarketManager key={workspace.slug} slug={workspace.slug} eventId={event} onSelect={(id) => setParams({ vue: "gestion", soiree: String(id) })} />
      : <PublicMarkets status={view === "resolved" ? "resolved" : "live"} />}
  </main>;
}

function PublicMarkets({ status }: { status: "live" | "resolved" }) {
  const { data, error, loading } = useLiveResource<{ items: Market[] }>(`/forum/polymarket?status=${status}`);
  if (data?.items.length) return <MarketList items={data.items} />;
  if (error && !data) return <div className="forum-alert" role="alert">Les marchés sont momentanément indisponibles.</div>;
  return <div className="forum-empty">{loading ? "Chargement des marchés…" : status === "live" ? "Aucun marché en cours. Ils apparaissent ici dès qu’une soirée en ouvre un." : "Aucun marché résolu pour l’instant."}</div>;
}

function MyPicks() {
  const { data, error, loading } = useLiveResource<{ items: Position[] }>("/polymarket/positions?limit=200");
  if (error && !data) return <div className="forum-alert" role="alert">{marketError(error)}</div>;
  // L'API renvoie une ligne par Pick, avec les totaux du marché : une seule suffit.
  const items = (data?.items ?? []).filter((item, index, all) => all.findIndex((other) => other.market_id === item.market_id) === index);
  if (!items.length) return <div className="forum-empty">{loading ? "Chargement de vos Picks…" : "Vous n’avez pas encore fait de Pick."}</div>;
  return <div className="forum-list">{items.map((item) => <Link className="forum-row" to={marketPath(item.market_id)} key={item.market_id}>
    <div><strong>{item.question}</strong><p>{[item.side_totals.yes ? `OUI : ${credits(item.side_totals.yes)}` : "", item.side_totals.no ? `NON : ${credits(item.side_totals.no)}` : ""].filter(Boolean).join(" · ")}</p></div>
    <span className="forum-badge">{item.status === "live" ? "En cours" : item.resolved_outcome ? `Résultat : ${sideLabel(item.resolved_outcome)}` : "Annulé"}</span>
  </Link>)}</div>;
}
