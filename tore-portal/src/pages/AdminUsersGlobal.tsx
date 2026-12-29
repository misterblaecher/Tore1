import { useState } from 'react'
import Layout from '../ui/Layout'
import { api } from '../lib/api'
import { InlineAlert } from '../lib/ui'

type UserRow = { id: string; displayName: string }
type SanctionRow = { id: number; type: string; status: string; reason: string }

export default function AdminUsersGlobal() {
  const [query, setQuery] = useState('')
  const [users, setUsers] = useState<UserRow[]>([])
  const [selected, setSelected] = useState<string | null>(null)
  const [sanctions, setSanctions] = useState<SanctionRow[]>([])
  const [error, setError] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const selectedName = users.find((u) => u.id === selected)?.displayName ?? selected

  async function run(action: () => Promise<void>) {
    if (busy) return
    setBusy(true)
    setError(null)
    try {
      await action()
    } catch (e: any) {
      setError(e?.message ?? 'Action impossible')
    } finally {
      setBusy(false)
    }
  }

  // Motif obligatoire : la fenêtre sert aussi de confirmation.
  function askReason(title: string): string | null {
    const answer = window.prompt(title)
    if (answer === null) return null
    if (answer.trim().length < 3) {
      setError('Indique un motif d’au moins 3 caractères.')
      return null
    }
    return answer.trim()
  }

  async function search() {
    const data = await api<{ items: UserRow[] }>(`/admin/users?query=${encodeURIComponent(query)}`)
    setUsers(data.items)
  }

  async function loadSanctions(userId: string) {
    setSelected(userId)
    const data = await api<{ items: SanctionRow[] }>(`/admin/users/${userId}/sanctions`)
    setSanctions(data.items)
  }

  async function createSanction() {
    if (!selected) return
    const reason = askReason(`Avertir ${selectedName} ? Indique le motif.`)
    if (!reason) return
    await api(`/admin/users/${selected}/sanctions`, {
      method: 'POST',
      headers: { 'Idempotency-Key': `sanction-${Date.now()}` },
      body: JSON.stringify({ type: 'WARN', reason }),
    })
    await loadSanctions(selected)
  }

  async function revoke(id: number) {
    if (!selected) return
    const reason = askReason(`Lever la sanction n° ${id} de ${selectedName} ? Indique le motif.`)
    if (!reason) return
    await api(`/admin/users/${selected}/sanctions/${id}/revoke`, {
      method: 'POST',
      headers: { 'Idempotency-Key': `revoke-${Date.now()}` },
      body: JSON.stringify({ reason }),
    })
    await loadSanctions(selected)
  }

  return (
    <Layout title="Utilisateurs">
      {error ? <InlineAlert tone="error">{error}</InlineAlert> : null}
      <div style={{ display: 'flex', gap: 8 }}>
        <input value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Nom ou identifiant" />
        <button onClick={() => run(search)} disabled={busy}>Rechercher</button>
      </div>
      <div style={{ marginTop: 12 }}>
        {users.map((u) => (
          <button key={u.id} onClick={() => run(() => loadSanctions(u.id))} style={{ display: 'block', marginBottom: 6 }}>
            {u.displayName} ({u.id})
          </button>
        ))}
      </div>
      {selected ? <button onClick={() => run(createSanction)} disabled={busy}>Avertir {selectedName}</button> : null}
      <ul>
        {sanctions.map((s) => (
          <li key={s.id}>
            #{s.id} {s.type} / {s.status} - {s.reason} {s.status === 'ACTIVE' ? <button onClick={() => run(() => revoke(s.id))} disabled={busy}>Lever</button> : null}
          </li>
        ))}
      </ul>
    </Layout>
  )
}
