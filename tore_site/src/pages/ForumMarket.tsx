import { FormEvent, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { ArrowLeft } from "lucide-react";
import { MarketBar, marketStatus } from "@/components/forum/MarketList";
import { useLiveResource } from "@/hooks/use-live-resource";
import { useStructureWrite } from "@/hooks/use-structure-resource";
import { credits, estimatedReward, isClosed, marketDate, MarketDetail, marketError, MarketResponse, MarketSettings, sideLabel } from "@/lib/polymarket";
import "@/styles/forum.css";
import "@/styles/forum-polymarket.css";

export default function ForumMarketPage() {
  const { marketId = "" } = useParams();
  const { data, error, reload } = useLiveResource<MarketResponse>(`/polymarket/markets/${encodeURIComponent(marketId)}`);
  const eventId = data?.detail.event_id ?? null;
  const settings = useLiveResource<MarketSettings>(eventId ? `/events/${eventId}/polymarket/settings` : null);
  const back = <Link className="forum-back-link" to="/forum/polymarket"><ArrowLeft size={15} /> Polymarket</Link>;
  if (!data) return <main className="forum-main">{back}{error ? <div className="forum-alert" role="alert">{marketError(error)}</div> : <div className="forum-empty">Chargement du marché…</div>}</main>;
  const { market } = data;
  const live = market.status === "live"; const contested = !market.isFinal && !live && market.disputesCount > 0;
  return <main className="forum-main" key={market.id}>
    {back}
    <div className="forum-main__head"><div><div className="forum-inline"><span className="forum-badge">{marketStatus({ status: market.status, resolvesAt: market.closesAt })}</span><span className="forum-muted">{market.autoRule ? "Résultat automatique" : market.type === "subjective" ? "Avis" : "Fait vérifiable"}</span></div><h1>{market.question}</h1></div></div>
    {error ? <div className="forum-alert" role="alert">Actualisation impossible. Les chiffres affichés peuvent dater.</div> : null}
    {!live ? <Outcome market={market} onChanged={reload} /> : null}
    <div className="forum-grid-2">
      <section className="forum-card"><h2>Répartition</h2><MarketBar yesPct={market.yesPct} /><HistoryChart points={market.history.map((point) => point.yesPct)} />
        <dl className="forum-market-facts">
          <div><dt>Pot commun</dt><dd>{credits(market.poolYes + market.poolNo)}</dd></div><div><dt>Participants</dt><dd>{market.participants}</dd></div>
          <div><dt>Fin des Picks</dt><dd>{marketDate(market.closesAt)}</dd></div>
          {market.autoRule?.observed != null ? <div><dt>Compté par TORÈ</dt><dd>{market.autoRule.observed} (seuil {market.autoRule.threshold})</dd></div> : null}
        </dl>
      </section>
      <div className="forum-market-side">
        {live ? <PickForm market={market} onPicked={reload} /> : null}
        {market.position.totalShares ? <section className="forum-card"><h2>Mes Picks</h2><dl className="forum-market-facts">
          {market.position.yesShares ? <div><dt>OUI · {credits(market.position.yesShares)}</dt><dd>{live ? `≈ ${credits(market.position.payoutYes)} si OUI` : null}</dd></div> : null}
          {market.position.noShares ? <div><dt>NON · {credits(market.position.noShares)}</dt><dd>{live ? `≈ ${credits(market.position.payoutNo)} si NON` : null}</dd></div> : null}</dl></section> : null}
        {settings.data?.canManage && eventId && (live || contested) ? <ResolveForm eventId={eventId} market={market} contested={contested} onResolved={reload} /> : null}
      </div>
    </div>
    <section className="forum-card" style={{ marginTop: 14 }}><h2>Règle du marché</h2><p className="forum-market-rules">{market.rules}</p><p className="forum-muted">Les crédits engagés forment un pot commun. Il est partagé entre les bonnes réponses, selon les crédits engagés par chacun.</p></section>
  </main>;
}

function HistoryChart({ points }: { points: number[] }) {
  if (points.length < 2) return null;
  const line = points.map((value, index) => `${(index / (points.length - 1)) * 300},${76 - value * 72}`).join(" ");
  return <figure className="forum-market-chart"><svg viewBox="0 0 300 80" preserveAspectRatio="none" role="img" aria-label="Évolution de la part du OUI"><line x1="0" x2="300" y1="40" y2="40" /><polyline points={line} /></svg><figcaption className="forum-muted">Part du OUI, Pick après Pick</figcaption></figure>;
}

function PickForm({ market, onPicked }: { market: MarketDetail; onPicked: () => void }) {
  const wallet = useLiveResource<{ balance_tickets: number }>("/wallet/me");
  const { busy, error, write } = useStructureWrite();
  const [amount, setAmount] = useState("5"); const [side, setSide] = useState<"yes" | "no" | null>(null); const [done, setDone] = useState(false);
  if (isClosed(market.closesAt)) return <section className="forum-card"><h2>Votre Pick</h2><p className="forum-muted">Les Picks sont terminés. Le résultat arrive bientôt.</p></section>;
  if (!market.participationEnabled) return <section className="forum-card"><h2>Votre Pick</h2><p className="forum-muted">Les Picks avec crédits ne sont pas encore ouverts.</p></section>;
  const stake = Number(amount); const balance = wallet.data?.balance_tickets;
  const tooMuch = balance != null && stake > balance; const valid = Number.isInteger(stake) && stake > 0 && !tooMuch;
  async function confirm() {
    if (!side || !valid) return;
    const saved = await write(`/polymarket/markets/${market.id}/buy`, "POST", { side, amountTickets: stake });
    if (saved) { setSide(null); setDone(true); onPicked(); wallet.reload(); }
  }
  return <section className="forum-card forum-form"><h2>Votre Pick</h2>
    <label>Crédits à engager{balance != null ? ` (solde : ${balance})` : ""}<input type="number" min={1} step={1} value={amount} disabled={busy} onChange={(event) => { setAmount(event.target.value); setSide(null); setDone(false); }} /></label>
    {tooMuch ? <p className="forum-danger">Votre solde est de {credits(balance ?? 0)}.</p> : null}
    {side ? <div className="forum-market-confirm">
      <p>Vous engagez <strong>{credits(stake)}</strong> sur <strong>{sideLabel(side)}</strong>. Si c’est la bonne réponse, vous recevez environ {credits(estimatedReward(market, side, stake))}. Sinon, ils sont perdus.</p>
      <div className="forum-inline"><button type="button" className="forum-button forum-button--primary" disabled={busy || !valid} onClick={() => void confirm()}>{busy ? "Envoi…" : `Confirmer ${sideLabel(side)}`}</button><button type="button" className="forum-button forum-button--ghost" disabled={busy} onClick={() => setSide(null)}>Annuler</button></div>
    </div> : <div className="forum-market-choices">{(["yes", "no"] as const).map((value) => <button type="button" key={value} className={`forum-button forum-market-choice--${value}`} disabled={!valid} onClick={() => { setSide(value); setDone(false); }}>Pick {sideLabel(value)}</button>)}</div>}
    {error ? <div className="forum-alert" role="alert">{marketError(error)}</div> : null}
    {done ? <p role="status">Votre Pick est enregistré.</p> : null}
  </section>;
}

function Outcome({ market, onChanged }: { market: MarketDetail; onChanged: () => void }) {
  const { busy, error, write } = useStructureWrite();
  const [open, setOpen] = useState(false); const [reason, setReason] = useState("");
  async function dispute(event: FormEvent) {
    event.preventDefault();
    if (await write(`/polymarket/bets/${market.id}/dispute`, "POST", { reason: reason.trim() })) { setOpen(false); onChanged(); }
  }
  const cancelled = market.status === "cancelled" || market.outcome === "VOID";
  return <section className="forum-card" style={{ marginBottom: 14 }}>
    <h2>{cancelled ? "Marché annulé : les crédits sont rendus." : `Résultat${market.isFinal ? "" : " provisoire"} : ${sideLabel(market.outcome)}`}</h2>
    {!market.isFinal ? <p className="forum-muted">{market.disputesCount ? "Le résultat est contesté. L’organisateur doit trancher avant tout versement." : `Les crédits sont versés après ${marketDate(market.disputeUntil)}, si personne ne conteste.`}{market.disputedByMe ? " Votre contestation est enregistrée." : ""}</p> : null}
    {market.canDispute && !open ? <button type="button" className="forum-button forum-button--ghost" style={{ marginTop: 12 }} onClick={() => setOpen(true)}>Contester</button> : null}
    {market.canDispute && open ? <form className="forum-form" style={{ marginTop: 12 }} onSubmit={(event) => void dispute(event)}><label>Pourquoi est-ce faux ?<textarea required minLength={3} maxLength={2000} value={reason} onChange={(event) => setReason(event.target.value)} /></label><button className="forum-button forum-button--primary" disabled={busy}>Envoyer la contestation</button></form> : null}
    {error ? <div className="forum-alert" role="alert">{marketError(error)}</div> : null}
  </section>;
}

function ResolveForm({ eventId, market, contested, onResolved }: { eventId: number; market: MarketDetail; contested: boolean; onResolved: () => void }) {
  const { busy, error, write } = useStructureWrite();
  const [outcome, setOutcome] = useState(""); const [reason, setReason] = useState("");
  async function submit(event: FormEvent) {
    event.preventDefault();
    if (await write(`/events/${eventId}/polymarket/${market.id}/resolve`, "POST", { outcome, reason: reason.trim() })) onResolved();
  }
  return <section className="forum-card"><h2>{contested ? "Trancher la contestation" : "Clôturer le marché"}</h2>
    <form className="forum-form" onSubmit={(event) => void submit(event)}>
      <label>Résultat<select required value={outcome} onChange={(event) => setOutcome(event.target.value)}><option value="">Choisir…</option><option value="YES">OUI</option><option value="NO">NON</option><option value="VOID">Annuler et rendre les crédits</option></select></label>
      <label>Raison<input required minLength={3} maxLength={500} value={reason} onChange={(event) => setReason(event.target.value)} /></label>
      <p className="forum-muted">{contested || outcome === "VOID" ? "Cette décision est définitive." : "Les participants ont ensuite une heure pour contester."}</p>
      {error ? <div className="forum-alert" role="alert">{marketError(error)}</div> : null}
      <button className="forum-button forum-button--primary" disabled={busy}>{busy ? "Envoi…" : "Valider le résultat"}</button>
    </form>
  </section>;
}
