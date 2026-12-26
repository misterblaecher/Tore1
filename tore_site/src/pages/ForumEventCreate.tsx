import { FormEvent, useRef, useState } from "react";
import { Link, useNavigate, useOutletContext, useParams } from "react-router-dom";
import { ArrowLeft } from "lucide-react";
import StructurePublication from "@/components/StructurePublication";
import { EventPageForm } from "@/components/forum/EventPageForm";
import { BLANK_TEMPLATE, draftBody, draftFromTemplate, draftProblem, EventDraft, EventTemplate, EVENT_TEMPLATES } from "@/lib/event-page";
import { createEvent, eventErrorMessage, managerPath, patchEvent, publishEvent, uploadEventBanner } from "@/lib/event-manager";
import type { ForumNavigationContext } from "@/lib/forum-navigation";
import "@/styles/forum.css";

export default function ForumEventCreatePage() {
  const { slug = "" } = useParams();
  const navigate = useNavigate();
  const workspace = useOutletContext<ForumNavigationContext | undefined>()?.workspace;
  const [draft, setDraft] = useState<EventDraft | null>(null);
  const [poster, setPoster] = useState<File | null>(null);
  const [busy, setBusy] = useState<"publish" | "draft" | null>(null);
  const [error, setError] = useState<string | null>(null);
  // Si la publication échoue après la création, on reprend le même brouillon.
  const draftId = useRef<number | null>(null);
  const sentPoster = useRef<File | null>(null);

  const choose = (template: EventTemplate) => { setDraft(draftFromTemplate(template, workspace?.city ?? "")); window.scrollTo({ top: 0 }); };

  async function finish(mode: "publish" | "draft") {
    if (!draft) return;
    const problem = draftProblem(draft);
    if (problem) { setError(problem); return; }
    setBusy(mode); setError(null);
    try {
      const body = draftBody(draft);
      if (draftId.current) await patchEvent(slug, draftId.current, body);
      else draftId.current = (await createEvent(slug, { ...body, visibility: "PRIVATE", publication_status: "DRAFT" })).id;
      if (poster && sentPoster.current !== poster) { await uploadEventBanner(slug, draftId.current, poster); sentPoster.current = poster; }
      if (mode === "draft") { navigate(managerPath(slug, draftId.current), { replace: true }); return; }
      const done = await publishEvent(slug, draftId.current);
      navigate(done.to, { state: done.state, replace: true });
    } catch (reason) {
      setError(`${eventErrorMessage(reason)}${draftId.current ? " Votre soirée est gardée en brouillon." : ""}`);
      setBusy(null);
    }
  }

  if (!draft) return <main className="forum-main">
    <Link className="forum-back-link" to={managerPath(slug)}><ArrowLeft size={15} /> Vos soirées</Link>
    <div className="forum-main__head"><div><h1>Choisissez un modèle</h1><p>La page de votre soirée est déjà remplie. Vous changez ensuite ce que vous voulez.</p></div><button type="button" className="forum-button forum-button--ghost" onClick={() => choose(BLANK_TEMPLATE)}>Partir d’une page vierge</button></div>
    <div className="forum-templates">{EVENT_TEMPLATES.map((template) => <button type="button" key={template.theme} className="forum-template forum-event-page" data-theme={template.theme} aria-label={`Modèle ${template.label}`} onClick={() => choose(template)}>
      <span className="forum-template__art"><strong>{template.label}</strong><small>{template.startTime} → {template.endTime}</small></span><span>{template.about}</span>
    </button>)}</div>
  </main>;

  return <main className="forum-main">
    <button type="button" className="forum-back-link" style={{ border: 0, padding: 0, background: "none", cursor: "pointer" }} disabled={Boolean(busy)} onClick={() => { if (window.confirm("Changer de modèle remplace les textes de la page. Continuer ?")) setDraft(null); }}><ArrowLeft size={15} /> Changer de modèle</button>
    <div className="forum-main__head"><div><h1>Votre soirée</h1><p>Cliquez sur un texte pour le modifier.</p></div></div>
    <StructurePublication slug={slug} canPublish hideWhenPublished />
    <form noValidate onSubmit={(event: FormEvent) => { event.preventDefault(); void finish("publish"); }}>
      <EventPageForm structure={slug} value={draft} onChange={(next) => { setError(null); setDraft(next); }} organizer={workspace?.name ?? "votre structure"} poster={poster} onPoster={setPoster} disabled={Boolean(busy)} />
      <div className="forum-savebar">{error ? <span className="forum-danger" role="alert">{error}</span> : <span className="forum-muted">Publier rend la soirée visible par tous, sur le Forum et dans l’app.</span>}
        <div className="forum-inline"><button type="button" className="forum-button forum-button--ghost" disabled={Boolean(busy)} onClick={() => void finish("draft")}>{busy === "draft" ? "Enregistrement…" : "Garder en brouillon"}</button>
          <button type="submit" className="forum-button forum-button--primary" disabled={Boolean(busy)}>{busy === "publish" ? "Publication…" : "Publier la soirée"}</button></div></div>
    </form>
  </main>;
}
