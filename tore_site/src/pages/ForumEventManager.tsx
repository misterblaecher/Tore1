import { FormEvent, useEffect, useState } from "react";
import { Link, useNavigate, useParams } from "react-router-dom";
import { ArrowLeft, FileText, Image, LockKeyhole, Plus, Search, Users } from "lucide-react";
import { apiFetch } from "@/lib/api";
import "@/styles/forum.css";
import { parseApiDate } from "@/lib/api-date";
import { appEventUrl, forumEventPath } from "@/lib/app-links";
import { EventPageForm } from "@/components/forum/EventPageForm";
import { draftBody, draftFromEvent, draftProblem, EventDraft } from "@/lib/event-page";
import { manageMarketsPath } from "@/lib/polymarket";
import { eventErrorMessage, managerPath, moduleOn, publishEvent, uploadEventBanner } from "@/lib/event-manager";

type Permissions = { read?: boolean; edit: boolean; publish: boolean; staff: boolean; documents: boolean; finance: boolean; recap: boolean };
type StructureSummary = { id: number; slug?: string | null; name: string; type?: string; city?: string | null; logoUrl?: string | null };
type Relation = { id: number; structure: StructureSummary; role: "OWNER" | "COHOST"; permissions: Omit<Permissions, "read">; createdAt?: string | null; updatedAt?: string | null };
type Tariff = { label: string; price_cents: number; description?: string | null };
type Staff = { items: { userId: string; displayName?: string | null; role: string; status: string; expiresAt?: string | null }[]; invitations: { id: number; targetUserId?: string | null; role: string; status: string; expiresAt?: string | null }[] };
type EventDocument = { id: number; title: string; fileUrl: string; folder?: string | null; visibility: string; structureId: number };
type EventAlbum = { id: number; title: string; status: string; visibility: string; structureId: number };
type RichEvent = {
  id: number; name: string; description?: string | null; startsAt?: string | null; endsAt?: string | null;
  venue?: string | null; city?: string | null; capacity?: number | null; entryPriceCents: number; tariffs: Tariff[];
  banner?: { fileId: string; name: string; mime: string; size: number; visibility: string; structureId: number } | null;
  address?: string | null; lat?: number | null; lng?: number | null; bannerUrl?: string | null; theme?: string | null; modulesOn: Record<string, boolean>; visibility: "PUBLIC" | "PRIVATE"; publicationStatus: "DRAFT" | "PUBLISHED"; eventState: string;
  relation: Relation; effectivePermissions: Permissions; owner?: Relation | null; cohosts: Relation[]; staff?: Staff | null;
  documents?: EventDocument[] | null; albums?: EventAlbum[] | null; finance?: { revenueCents: number; costsCents: number; resultCents: number } | null; canReadFinance: boolean;
};
type EventList = { items: RichEvent[] };
type SearchResult = { items: StructureSummary[] };
type UploadResult = { id: string; originalName: string };

const PERMISSION_LABELS = { edit: "Modifier", publish: "Publier", staff: "Équipe", documents: "Documents", finance: "Finances", recap: "Album et souvenirs" };
const ROLE_LABELS: Record<string, string> = { HELPER: "Aide", ENTRY: "Entrée", MANAGER: "Responsable", BAR: "Bar" };
const EMPTY_PERMISSIONS: Omit<Permissions, "read"> = { edit: false, publish: false, staff: false, documents: false, finance: false, recap: false };

function fmt(value?: string | null) { return value ? new Intl.DateTimeFormat("fr-BE", { dateStyle: "medium", timeStyle: "short" }).format(parseApiDate(value)) : "À confirmer"; }
function money(value?: number | null) { return value == null ? "—" : `${(value / 100).toLocaleString("fr-BE", { minimumFractionDigits: 2 })} €`; }
function idem() { return `event-manager-${Date.now()}-${Math.random().toString(36).slice(2, 8)}`; }
function ErrorBox({ error }: { error: unknown }) { return error ? <div className="forum-alert">{eventErrorMessage(error)}</div> : null; }

export default function ForumEventManagerPage() {
  const { slug = "", eventId } = useParams();
  return eventId ? <EventEditor slug={slug} eventId={Number(eventId)} /> : <EventIndex slug={slug} />;
}

function StatusBadge({ item }: { item: RichEvent }) {
  return <span className="forum-badge">{item.publicationStatus === "PUBLISHED" ? "Publiée" : "Brouillon"}</span>;
}

function EventIndex({ slug }: { slug: string }) {
  const [items, setItems] = useState<RichEvent[] | null>(null); const [error, setError] = useState<unknown>(null);
  useEffect(() => {
    let active = true;
    void apiFetch<EventList>(`/forum/structures/${encodeURIComponent(slug)}/event-manager`)
      .then((data) => { if (active) setItems(data.items ?? []); }).catch((reason) => { if (active) setError(reason); });
    return () => { active = false; };
  }, [slug]);
  const isPast = (item: RichEvent) => { const end = item.endsAt || item.startsAt; return Boolean(end && parseApiDate(end) < new Date()); };
  const groups: [string, RichEvent[]][] = items ? [
    ["Brouillons à terminer", items.filter((item) => item.publicationStatus !== "PUBLISHED" && !isPast(item))],
    ["À venir", items.filter((item) => item.publicationStatus === "PUBLISHED" && !isPast(item))],
    ["Passées", items.filter(isPast).reverse()],
  ] : [];
  const create = <Link className="forum-button forum-button--primary" to={`${managerPath(slug)}/new`}><Plus size={14}/> Créer une soirée</Link>;
  return <main className="forum-main">
    <div className="forum-main__head"><div><h1>Vos soirées</h1><p>Préparez, publiez et suivez les soirées de la structure.</p></div>{create}</div>
    <ErrorBox error={error}/>
    {!items && !error ? <div className="forum-empty">Chargement des soirées…</div> : null}
    {items && !items.length ? <section className="forum-card"><h2>Aucune soirée pour l’instant</h2><p className="forum-muted">Trois étapes suffisent : l’essentiel, l’ambiance, puis la publication.</p></section> : null}
    {groups.filter(([, rows]) => rows.length).map(([title, rows]) => <section className="forum-card" key={title} style={{ marginBottom: 14 }}><h2>{title}</h2><div className="forum-list">{rows.map((item) =>
      <div className="forum-row" key={item.id}><div><strong>{item.name}</strong><p>{fmt(item.startsAt)} · {item.venue || item.city || "Lieu à confirmer"}{item.relation.role === "COHOST" ? " · co-organisée" : ""}</p></div>
        <div className="forum-inline"><StatusBadge item={item}/>{item.publicationStatus === "PUBLISHED" ? <Link className="forum-button forum-button--ghost" to={forumEventPath(item)} aria-label={`Voir ${item.name}`}>Voir</Link> : null}<Link className="forum-button forum-button--ghost" to={managerPath(slug, item.id)} aria-label={`Gérer ${item.name}`}>Gérer</Link></div></div>)}</div></section>)}
  </main>;
}

function EventEditor({ slug, eventId }: { slug: string; eventId: number }) {
  const navigate = useNavigate();
  const [data, setData] = useState<RichEvent | null>(null); const [error, setError] = useState<string | null>(null); const [busy, setBusy] = useState(false); const [saved, setSaved] = useState(false);
  const [draft, setDraft] = useState<EventDraft | null>(null); const [tariffs, setTariffs] = useState<Tariff[]>([]);
  const fetchEvent = () => apiFetch<RichEvent>(`/forum/structures/${encodeURIComponent(slug)}/event-manager/${eventId}`);
  // Les panneaux annexes rechargent la fiche sans effacer une saisie en cours.
  const fail = (reason: unknown) => setError(eventErrorMessage(reason));
  const refresh = () => void fetchEvent().then(setData).catch(fail);
  const load = () => fetchEvent().then((payload) => { setData(payload); setDraft(draftFromEvent(payload)); setTariffs(payload.tariffs || []); }).catch(fail);
  useEffect(() => { void load(); }, [slug, eventId]);
  const can = data?.effectivePermissions; const isOwner = data?.relation.role === "OWNER"; const published = data?.publicationStatus === "PUBLISHED";
  const changes = () => ({ ...draftBody(draft!), tariffs });
  const url = `/forum/structures/${encodeURIComponent(slug)}/event-manager/${eventId}`;
  async function run(action: () => Promise<unknown>) { setBusy(true); setError(null); setSaved(false); try { await action(); } catch (reason) { fail(reason); } finally { setBusy(false); } }
  const valid = () => { const problem = draftProblem(draft!); setError(problem); return !problem; };
  const save = (event: FormEvent) => { event.preventDefault(); if (valid()) void run(async () => { await apiFetch(url, { method:"PATCH", body:JSON.stringify(changes()) }); await load(); setSaved(true); }); };
  // Publier enregistre aussi ce qui vient d'être modifié, puis ouvre la page publique.
  const publish = () => valid() && run(async () => { const done = await publishEvent(slug, eventId, can?.edit ? changes() : {}); navigate(done.to, { state: done.state }); });
  const unpublish = () => run(async () => { await apiFetch(url, { method:"PATCH", body:JSON.stringify({ publication_status:"DRAFT", visibility:"PRIVATE" }) }); refresh(); });
  if (!data || !draft) return <main className="forum-main">{error ? <div className="forum-alert" role="alert">{error}</div> : null}{error ? null : <div className="forum-empty">Chargement de la soirée…</div>}</main>;
  return <main className="forum-main">
    <Link className="forum-back-link" to={managerPath(slug)}><ArrowLeft size={15}/> Vos soirées</Link>
    <div className="forum-main__head"><div><StatusBadge item={data}/><h1>{data.name}</h1><p>{published ? "Visible par tous sur le Forum et dans l’application." : "Seuls les organisateurs voient cette soirée."}</p></div>
      <div className="forum-inline">{published ? <><Link className="forum-button forum-button--primary" to={forumEventPath(data)}>Voir la page publique</Link><a className="forum-button forum-button--ghost" href={appEventUrl(eventId)}>Voir dans l’app</a></> : null}{moduleOn(data.modulesOn ?? {}, "polymarket") ? <Link className="forum-button forum-button--ghost" to={manageMarketsPath(eventId)}>Gérer le Polymarket</Link> : null}{can?.publish ? published ? <button className="forum-button forum-button--ghost" disabled={busy} onClick={() => void unpublish()}>Repasser en brouillon</button> : <button className="forum-button forum-button--primary" disabled={busy} onClick={() => void publish()}>{busy ? "Un instant…" : "Publier la soirée"}</button> : null}</div></div>
    <form noValidate onSubmit={save}>
      <EventPageForm structure={slug} value={draft} onChange={(next) => { setSaved(false); setError(null); setDraft(next); }} organizer={data.owner?.structure.name ?? data.relation.structure.name} coverUrl={data.bannerUrl} disabled={!can?.edit || busy} onPoster={(file) => void run(async () => { await uploadEventBanner(slug, eventId, file); refresh(); })}>
        <section className="forum-card forum-form" style={{ marginTop: 14 }}><Tariffs tariffs={tariffs} disabled={!can?.edit} onChange={(next) => { setSaved(false); setTariffs(next); }}/></section>
      </EventPageForm>
      <div className="forum-savebar">{error ? <span className="forum-danger" role="alert">{error}</span> : <span className="forum-muted" role="status">{saved ? "Modifications enregistrées." : "Cliquez sur un texte pour le modifier."}</span>}
        {can?.edit ? <button className={`forum-button ${published ? "forum-button--primary" : "forum-button--ghost"}`} type="submit" disabled={busy}>{busy ? "Enregistrement…" : "Enregistrer"}</button> : null}</div>
    </form>
    <details className="forum-more"><summary>Co-organisateurs, équipe, documents et finances</summary>
      {isOwner ? <Cohosts slug={slug} eventId={eventId} rows={data.cohosts} onChanged={refresh}/> : null}{can?.staff ? <StaffPanel slug={slug} eventId={eventId} staff={data.staff} onChanged={refresh}/> : null}
      <div className="forum-grid-2">{can?.documents ? <DocumentsPanel slug={slug} eventId={eventId} documents={data.documents || []} onChanged={refresh}/> : null}{can?.recap ? <AlbumsPanel slug={slug} eventId={eventId} albums={data.albums || []} onChanged={refresh}/> : null}</div>
      {data.canReadFinance && data.finance ? <section className="forum-card"><div className="forum-section-title"><h2>Finances</h2><LockKeyhole size={20}/></div><div className="forum-inline"><Metric label="Recettes" value={money(data.finance.revenueCents)}/><Metric label="Coûts" value={money(data.finance.costsCents)}/><Metric label="Résultat" value={money(data.finance.resultCents)}/></div></section> : null}
    </details>
  </main>;
}

function Tariffs({ tariffs, disabled, onChange }: { tariffs: Tariff[]; disabled: boolean; onChange:(value:Tariff[])=>void }) {
  const [label,setLabel]=useState(""); const [price,setPrice]=useState("");
  return <div><strong>Tarifs supplémentaires (facultatif)</strong><div className="forum-list">{tariffs.map((tariff,index)=><div className="forum-row" key={`${tariff.label}-${index}`}><div><strong>{tariff.label}</strong><p>{money(tariff.price_cents)}</p></div>{!disabled?<button type="button" className="forum-button forum-button--ghost forum-danger" onClick={()=>onChange(tariffs.filter((_,i)=>i!==index))}>Retirer</button>:null}</div>)}</div>{!disabled?<div className="forum-tariff-add"><input aria-label="Nom du tarif" placeholder="Ex. Prévente" value={label} onChange={(e)=>setLabel(e.target.value)}/><input aria-label="Prix du tarif" placeholder="Prix €" type="number" step="0.01" min="0" value={price} onChange={(e)=>setPrice(e.target.value)}/><button className="forum-button forum-button--ghost" type="button" onClick={()=>{if(!label.trim())return;onChange([...tariffs,{label:label.trim(),price_cents:Math.round(Number(price||0)*100)}]);setLabel("");setPrice("");}}><Plus size={13}/> Ajouter</button></div>:null}</div>;
}

function Cohosts({ slug, eventId, rows, onChanged }: { slug:string; eventId:number; rows:Relation[]; onChanged:()=>void }) {
  const [q,setQ]=useState(""); const [results,setResults]=useState<StructureSummary[]>([]); const [selected,setSelected]=useState<StructureSummary|null>(null); const [permissions,setPermissions]=useState({...EMPTY_PERMISSIONS}); const [error,setError]=useState<unknown>(null);
  useEffect(()=>{ if(q.trim().length<2){setResults([]);return;} const timer=window.setTimeout(()=>void apiFetch<SearchResult>(`/forum/structures/${slug}/cohost-structure-search?q=${encodeURIComponent(q.trim())}`).then((r)=>setResults(r.items||[])).catch(setError),250); return()=>window.clearTimeout(timer);},[q,slug]);
  async function add(){if(!selected)return;try{await apiFetch(`/forum/structures/${slug}/event-manager/${eventId}/cohosts`,{method:"POST",body:JSON.stringify({structure_id:selected.id,permissions})});setSelected(null);setQ("");setPermissions({...EMPTY_PERMISSIONS});onChanged();}catch(reason){setError(reason);}}
  async function update(row:Relation, next:Omit<Permissions,"read">){try{await apiFetch(`/forum/structures/${slug}/event-manager/${eventId}/cohosts/${row.structure.id}`,{method:"PATCH",body:JSON.stringify({permissions:next})});onChanged();}catch(reason){setError(reason);}}
  async function remove(row:Relation){try{await apiFetch(`/forum/structures/${slug}/event-manager/${eventId}/cohosts/${row.structure.id}`,{method:"DELETE"});onChanged();}catch(reason){setError(reason);}}
  return <section className="forum-card"><div className="forum-section-title"><div><h2>Co-organisateurs</h2></div><Users size={20}/></div><ErrorBox error={error}/><div className="forum-list">{rows.map((row)=><div className="forum-row" key={row.structure.id}><div><strong>{row.structure.name}</strong><p>{row.structure.city || "Ville non renseignée"}</p><PermissionChecks value={row.permissions} onChange={(next)=>void update(row,next)}/></div><button className="forum-button forum-button--ghost forum-danger" onClick={()=>void remove(row)}>Retirer</button></div>)}</div><div className="forum-form" style={{marginTop:16}}><label>Rechercher une structure<div className="forum-inline"><Search size={15}/><input value={q} onChange={(e)=>setQ(e.target.value)} placeholder="Nom ou ville"/></div></label>{results.length?<div className="forum-list">{results.map((item)=><button type="button" className="forum-row" key={item.id} onClick={()=>{setSelected(item);setQ(item.name);setResults([]);}}><div><strong>{item.name}</strong><p>{item.type} · {item.city || "—"}</p></div></button>)}</div>:null}{selected?<><p className="forum-muted">Ajout : <strong>{selected.name}</strong>. Cochez ce que cette structure pourra faire.</p><PermissionChecks value={permissions} onChange={setPermissions}/><button className="forum-button forum-button--primary" type="button" onClick={()=>void add()}>Ajouter comme co-organisateur</button></>:null}</div></section>;
}
function PermissionChecks({value,onChange}:{value:Omit<Permissions,"read">;onChange:(value:Omit<Permissions,"read">)=>void}){return <div className="forum-inline" style={{flexWrap:"wrap",marginTop:8}}>{(["edit","publish","staff","documents","finance","recap"] as const).map((key)=><label className="forum-inline" key={key}><input type="checkbox" checked={value[key]} onChange={(e)=>onChange({...value,[key]:e.target.checked})}/>{PERMISSION_LABELS[key]}</label>)}</div>}
function StaffPanel({slug,eventId,staff,onChanged}:{slug:string;eventId:number;staff?:Staff|null;onChanged:()=>void}){const [userId,setUserId]=useState("");const [role,setRole]=useState("HELPER");const [error,setError]=useState<unknown>(null);async function invite(e:FormEvent){e.preventDefault();try{await apiFetch(`/forum/structures/${slug}/event-manager/${eventId}/staff-invitations`,{method:"POST",headers:{"Idempotency-Key":idem()},body:JSON.stringify({target_user_id:userId,role,expires_in_hours:12})});setUserId("");onChanged();}catch(reason){setError(reason);}}return <section className="forum-card"><div className="forum-section-title"><div><h2>Équipe de la soirée</h2></div><Users size={20}/></div><ErrorBox error={error}/><div className="forum-list">{staff?.items?.map((item)=><div className="forum-row" key={item.userId}><div><strong>{item.displayName||item.userId}</strong><p>{ROLE_LABELS[item.role]||item.role} · {item.status==="ACTIVE"?"actif":"accès retiré"}</p></div></div>)}</div><form className="forum-inline" onSubmit={invite} style={{marginTop:12}}><input required value={userId} onChange={(e)=>setUserId(e.target.value)} placeholder="ID utilisateur TORÈ"/><select value={role} onChange={(e)=>setRole(e.target.value)}>{Object.entries(ROLE_LABELS).map(([value,label])=><option key={value} value={value}>{label}</option>)}</select><button className="forum-button forum-button--primary" type="submit">Inviter</button></form></section>}
function DocumentsPanel({slug,eventId,documents,onChanged}:{slug:string;eventId:number;documents:EventDocument[];onChanged:()=>void}){const [title,setTitle]=useState("");const [file,setFile]=useState<File|undefined>();const [error,setError]=useState<unknown>(null);async function submit(e:FormEvent){e.preventDefault();if(!file)return;try{const body=new FormData();body.append("file",file);body.append("purpose","DOCUMENT");const uploaded=await apiFetch<UploadResult>(`/forum/structures/${slug}/files`,{method:"POST",body});await apiFetch(`/forum/structures/${slug}/event-manager/${eventId}/documents`,{method:"POST",body:JSON.stringify({title,file_id:uploaded.id,visibility:"STRUCTURE_MEMBERS"})});setTitle("");setFile(undefined);onChanged();}catch(reason){setError(reason);}}return <section className="forum-card"><div className="forum-section-title"><div><h2>Documents</h2></div><FileText size={20}/></div><ErrorBox error={error}/><div className="forum-list">{documents.map((doc)=><div className="forum-row" key={doc.id}><div><strong>{doc.title}</strong></div></div>)}</div><form className="forum-form" onSubmit={submit}><label>Titre<input required value={title} onChange={(e)=>setTitle(e.target.value)}/></label><label>Fichier<input required type="file" onChange={(e)=>setFile(e.target.files?.[0])}/></label><button className="forum-button forum-button--primary" type="submit">Ajouter</button></form></section>}
function AlbumsPanel({slug,eventId,albums,onChanged}:{slug:string;eventId:number;albums:EventAlbum[];onChanged:()=>void}){const [title,setTitle]=useState("");const [error,setError]=useState<unknown>(null);async function submit(e:FormEvent){e.preventDefault();try{await apiFetch(`/forum/structures/${slug}/event-manager/${eventId}/albums`,{method:"POST",body:JSON.stringify({title,visibility:"STRUCTURE_MEMBERS"})});setTitle("");onChanged();}catch(reason){setError(reason);}}return <section className="forum-card"><div className="forum-section-title"><div><h2>Albums</h2></div><Image size={20}/></div><ErrorBox error={error}/><div className="forum-list">{albums.map((album)=><div className="forum-row" key={album.id}><div><strong>{album.title}</strong><p>{album.status==="PUBLISHED"?"Publié":"Brouillon"}</p></div></div>)}</div><form className="forum-inline" onSubmit={submit}><input required value={title} onChange={(e)=>setTitle(e.target.value)} placeholder="Titre de l’album"/><button className="forum-button forum-button--primary" type="submit">Créer l’album</button></form></section>}
function Metric({label,value}:{label:string;value:string}){return <div className="forum-metric"><span>{label}</span><strong>{value}</strong></div>}
