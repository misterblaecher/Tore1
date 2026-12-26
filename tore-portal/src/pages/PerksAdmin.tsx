import { useEffect, useState, type FormEvent } from 'react'
import Layout from '../ui/Layout'
import { api, ApiError } from '../lib/api'
import { Button, Card, InlineAlert } from '../lib/ui'

type Perk = { id: number; title: string; description?: string | null; minLevel: number; remaining?: number | null; isActive: boolean }

function explain(error: unknown) {
  if (error instanceof ApiError) {
    if (error.reason === 'code_not_found') return 'Code inconnu, ou offert par un autre lieu.'
    if (error.reason === 'code_already_used') return 'Ce code a déjà servi.'
    if (error.status === 403) return 'Réservé aux responsables du bar.'
    return error.message
  }
  return 'Action impossible. Réessaie.'
}

export default function PerksAdmin() {
  const [items, setItems] = useState<Perk[]>([])
  const [form, setForm] = useState({ title: '', description: '', minLevel: '1', stock: '' })
  const [code, setCode] = useState('')
  const [message, setMessage] = useState<{ tone: 'error' | 'success'; text: string } | null>(null)
  const [busy, setBusy] = useState(false)

  const load = async () => setItems((await api<{ items: Perk[] }>('/partner/portal/perks')).items)
  useEffect(() => {
    load().catch((e) => setMessage({ tone: 'error', text: explain(e) }))
  }, [])

  async function run(action: () => Promise<string>) {
    setBusy(true)
    setMessage(null)
    try {
      const text = await action()
      await load()
      setMessage({ tone: 'success', text })
    } catch (e) {
      setMessage({ tone: 'error', text: explain(e) })
    } finally {
      setBusy(false)
    }
  }

  function redeem(event: FormEvent) {
    event.preventDefault()
    void run(async () => {
      const result = await api<{ title: string }>('/partner/portal/perks/redeem', { method: 'POST', body: JSON.stringify({ code }) })
      setCode('')
      return `Code valable : ${result.title}`
    })
  }

  function create(event: FormEvent) {
    event.preventDefault()
    void run(async () => {
      await api('/partner/portal/perks', { method: 'POST', body: JSON.stringify({ title: form.title, description: form.description || null, minLevel: Number(form.minLevel), stock: form.stock ? Number(form.stock) : null }) })
      setForm({ title: '', description: '', minLevel: '1', stock: '' })
      return 'Avantage publié dans l’app.'
    })
  }

  return (
    <Layout title="Avantages">
      {message ? <InlineAlert tone={message.tone}>{message.text}</InlineAlert> : null}
      <Card>
        <strong>Valider un code</strong>
        <form onSubmit={redeem} style={{ display: 'flex', gap: 8, marginTop: 10 }}>
          <input required minLength={6} maxLength={16} placeholder="Code du client" value={code} autoComplete="off" onChange={(e) => setCode(e.target.value.toUpperCase())} />
          <Button disabled={busy}>Valider</Button>
        </form>
      </Card>
      <Card>
        <strong>Nouvel avantage</strong>
        <form onSubmit={create} style={{ display: 'grid', gap: 8, marginTop: 10 }}>
          <input required minLength={3} maxLength={120} placeholder="Titre (ex. Entrée prioritaire)" value={form.title} onChange={(e) => setForm({ ...form, title: e.target.value })} />
          <textarea maxLength={500} placeholder="Détail (facultatif)" value={form.description} onChange={(e) => setForm({ ...form, description: e.target.value })} />
          <label>Niveau minimum <input required type="number" min={1} max={50} value={form.minLevel} onChange={(e) => setForm({ ...form, minLevel: e.target.value })} /></label>
          <label>Quantité (vide = illimité) <input type="number" min={1} value={form.stock} onChange={(e) => setForm({ ...form, stock: e.target.value })} /></label>
          <Button disabled={busy}>Publier</Button>
        </form>
      </Card>
      <Card>
        <strong>Avantages publiés</strong>
        <ul>
          {items.map((perk) => (
            <li key={perk.id} style={{ marginBottom: 6 }}>
              {perk.title} · niveau {perk.minLevel} · {perk.remaining == null ? 'illimité' : `${perk.remaining} restants`}{' '}
              {perk.isActive ? <Button variant="secondary" disabled={busy} onClick={() => void run(async () => { await api(`/partner/portal/perks/${perk.id}`, { method: 'DELETE' }); return 'Avantage retiré.' })}>Retirer</Button> : '(retiré)'}
            </li>
          ))}
        </ul>
        {items.length === 0 ? <p>Aucun avantage pour l’instant.</p> : null}
      </Card>
    </Layout>
  )
}
