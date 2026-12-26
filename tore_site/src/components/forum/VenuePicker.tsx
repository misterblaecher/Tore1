import { lazy, Suspense, useEffect, useMemo, useRef, useState } from "react";
import { MapPin, Search } from "lucide-react";
import { addressAt, KnownVenue, loadVenues, searchAddress, Venue } from "@/lib/venues";

const VenueMap = lazy(() => import("@/components/forum/VenueMap"));

/** Un lieu connu, une adresse cherchée, ou un point posé sur la carte. */
export function VenuePicker({ value, structure, disabled, onChange }: { value: Venue; structure: string; disabled?: boolean; onChange: (changes: Partial<Venue>) => void }) {
  const [known, setKnown] = useState<KnownVenue[]>([]);
  const [query, setQuery] = useState("");
  const [results, setResults] = useState<Venue[] | null>(null);
  const [failed, setFailed] = useState(false);
  const pickCount = useRef(0);
  const positioned = value.lat != null && value.lng != null;

  useEffect(() => { let active = true; void loadVenues(structure).then((items) => { if (active) setKnown(items); }).catch(() => undefined); return () => { active = false; }; }, [structure]);
  useEffect(() => {
    const text = query.trim(); setFailed(false);
    if (text.length < 3) { setResults(null); return; }
    const abort = new AbortController();
    const timer = window.setTimeout(() => void searchAddress(text, abort.signal).then(setResults).catch(() => { if (!abort.signal.aborted) { setResults(null); setFailed(true); } }), 450);
    return () => { window.clearTimeout(timer); abort.abort(); };
  }, [query]);

  const groups = useMemo(() => [...new Set(known.map((item) => item.group))], [known]);
  const selected = known.findIndex((item) => item.name === value.venue && item.lat === value.lat && item.lng === value.lng);

  function chooseKnown(index: string) {
    const item = known[Number(index)];
    if (index === "" || !item) return;
    pickCount.current += 1; setQuery("");
    onChange({ venue: item.name, address: item.address ?? "", city: item.city ?? value.city, lat: item.lat, lng: item.lng });
  }
  function chooseResult(item: Venue) {
    pickCount.current += 1; setQuery("");
    onChange({ venue: item.venue || value.venue, address: item.address, city: item.city || value.city, lat: item.lat, lng: item.lng });
  }
  async function chooseOnMap(at: { lat: number; lng: number }) {
    const count = ++pickCount.current;
    // L'ancienne adresse ne correspond plus au point : on la retire tout de suite.
    onChange({ ...at, address: "" });
    const found = await addressAt(at.lat, at.lng).catch(() => null);
    if (found && count === pickCount.current) onChange({ address: found.address, ...(found.city ? { city: found.city } : {}) });
  }

  return <div className="forum-venue">
    <div className="forum-fields">
      <label>Lieu connu<select value={selected < 0 ? "" : selected} disabled={!known.length} onChange={(e) => chooseKnown(e.target.value)}>
        <option value="">Choisir dans la liste</option>
        {groups.map((group) => <optgroup key={group} label={group}>{known.map((item, index) => item.group === group ? <option key={`${item.name}-${index}`} value={index}>{item.name}</option> : null)}</optgroup>)}
      </select></label>
      <label className="forum-venue__search">Ou chercher une adresse<span><Search size={15} /><input type="search" placeholder="Ex. Rue d’Amay 4, Liège" value={query} onChange={(e) => setQuery(e.target.value)} onKeyDown={(e) => { if (e.key === "Enter") { e.preventDefault(); if (results?.[0]) chooseResult(results[0]); } }} /></span></label>
    </div>
    {results ? <div className="forum-venue__results">{results.length ? results.map((item, index) => <button type="button" key={index} onClick={() => chooseResult(item)}><MapPin size={14} /><span>{item.venue ? <strong>{item.venue}</strong> : null} {item.address}</span></button>) : <p className="forum-muted">Aucune adresse trouvée. Placez le lieu sur la carte.</p>}</div> : null}
    {failed ? <p className="forum-muted" role="status">La recherche d’adresse ne répond pas. Placez le lieu directement sur la carte.</p> : null}
    <Suspense fallback={<div className="forum-map" />}><VenueMap position={positioned ? { lat: value.lat!, lng: value.lng! } : null} disabled={disabled} onPick={(at) => void chooseOnMap(at)} /></Suspense>
    <p className={positioned ? "forum-muted" : "forum-danger"} role="status">{positioned ? "Déplacez le repère si besoin." : "Cliquez sur la carte pour placer la soirée. Sans position, elle n’apparaît pas sur la carte de l’application."}</p>
    <div className="forum-fields">
      <label>Nom du lieu<input maxLength={255} placeholder="Ex. L’Embuscade" value={value.venue} onChange={(e) => onChange({ venue: e.target.value })} /></label>
      <label>Adresse<input maxLength={255} value={value.address} onChange={(e) => onChange({ address: e.target.value })} /></label>
      <label>Ville<input maxLength={120} value={value.city} onChange={(e) => onChange({ city: e.target.value })} /></label>
    </div>
  </div>;
}
