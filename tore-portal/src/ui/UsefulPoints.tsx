import { useEffect, useState, type FormEvent } from 'react'
import { api } from '../lib/api'
import { Button, Card, InlineAlert } from '../lib/ui'

const kinds: Record<string, string> = { WATER: 'Eau', TOILET: 'Toilettes', MEETING: 'Point de rendez-vous', SAFE: 'Safe zone', TD: 'Lieu de TD', FOOD: 'Manger' }
type Point = { id: number; kind: string; name: string; note?: string | null; lat: number; lng: number }

/** Points utiles affichés sur la carte de l'app (eau, toilettes, safe zone…). */
export default function UsefulPoints({ listPath, writePath, disabled = false }: { listPath: string; writePath: string; disabled?: boolean }) {
  const [items, setItems] = useState<Point[]>([])
  const [form, setForm] = useState({ kind: 'WATER', name: '', note: '', lat: '', lng: '' })
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)

  const load = async () => setItems((await api<{ items: Point[] }>(listPath)).items)
  useEffect(() => {
    load().catch((e: any) => setError(e?.message ?? 'Chargement impossible'))
  }, [listPath])

  async function run(action: () => Promise<unknown>) {
    setBusy(true)
    setError(null)
    try {
      await action()
      await load()
      return true
    } catch (e: any) {
      setError(e?.message ?? 'Action impossible')
      return false
    } finally {
      setBusy(false)
    }
  }

  async function add(event: FormEvent) {
    event.preventDefault()
    const lat = Number(form.lat.replace(',', '.'))
    const lng = Number(form.lng.replace(',', '.'))
    if (!form.lat.trim() || !form.lng.trim() || !Number.isFinite(lat) || !Number.isFinite(lng)) {
      setError('Latitude ou longitude invalide. Exemple : 50,6412 et 5,5718')
      return
    }
    const ok = await run(() => api(writePath, { method: 'POST', body: JSON.stringify({ kind: form.kind, name: form.name, note: form.note || null, lat, lng }) }))
    if (ok) setForm({ kind: form.kind, name: '', note: '', lat: '', lng: '' })
  }

  return (
    <Card>
      <strong>Points utiles sur la carte</strong>
      {error ? <InlineAlert tone="error">{error}</InlineAlert> : null}
      <ul>
        {items.map((point) => (
          <li key={point.id} style={{ marginBottom: 6 }}>
            {kinds[point.kind] ?? point.kind} · {point.name}{point.note ? ` (${point.note})` : ''}{' '}
            <Button variant="secondary" disabled={busy || disabled} onClick={() => run(() => api(`${writePath}/${point.id}`, { method: 'DELETE' }))}>Retirer</Button>
          </li>
        ))}
      </ul>
      {items.length === 0 ? <p>Aucun point pour l’instant.</p> : null}
      <form onSubmit={add} style={{ display: 'grid', gap: 8 }}>
        <select aria-label="Type" value={form.kind} onChange={(e) => setForm({ ...form, kind: e.target.value })}>
          {Object.entries(kinds).map(([key, label]) => <option key={key} value={key}>{label}</option>)}
        </select>
        <input required minLength={2} maxLength={120} placeholder="Nom" value={form.name} onChange={(e) => setForm({ ...form, name: e.target.value })} />
        <input maxLength={280} placeholder="Précision (facultatif)" value={form.note} onChange={(e) => setForm({ ...form, note: e.target.value })} />
        <input required inputMode="decimal" placeholder="Latitude" value={form.lat} onChange={(e) => setForm({ ...form, lat: e.target.value })} />
        <input required inputMode="decimal" placeholder="Longitude" value={form.lng} onChange={(e) => setForm({ ...form, lng: e.target.value })} />
        <Button disabled={busy || disabled}>Ajouter le point</Button>
      </form>
    </Card>
  )
}
