import { useEffect, useState } from 'react'
import Layout from '../ui/Layout'
import { api } from '../lib/api'
import { InlineAlert } from '../lib/ui'

type FlagRow = { key: string; enabled: boolean; reason: string }

export default function AdminFlagsGlobal() {
  const [flags, setFlags] = useState<FlagRow[]>([])
  const [error, setError] = useState<string | null>(null)

  async function load() {
    setError(null)
    try {
      const data = await api<{ items: FlagRow[] }>('/admin/flags')
      setFlags(data.items)
    } catch (e: any) {
      setError(e?.message ?? 'Chargement impossible')
    }
  }

  useEffect(() => {
    void load()
  }, [])

  async function save(flag: FlagRow) {
    if (!window.confirm(`${flag.enabled ? 'Activer' : 'Désactiver'} « ${flag.key} » pour tout TORÈ ?`)) return
    setError(null)
    try {
      await api('/admin/flags', {
        method: 'PUT',
        headers: { 'Idempotency-Key': `flag-${flag.key}-${Date.now()}` },
        body: JSON.stringify(flag),
      })
    } catch (e: any) {
      setError(e?.message ?? 'Enregistrement impossible')
      return
    }
    await load()
  }

  return (
    <Layout title="Interrupteurs globaux">
      {error ? <InlineAlert tone="error">{error}</InlineAlert> : null}
      <button onClick={load}>Refresh</button>
      <ul>
        {flags.map((f) => (
          <li key={f.key}>
            <strong>{f.key}</strong>
            <label style={{ marginLeft: 8 }}>
              <input type="checkbox" checked={f.enabled} onChange={(e) => setFlags((prev) => prev.map((row) => (row.key === f.key ? { ...row, enabled: e.target.checked } : row)))} /> enabled
            </label>
            <input value={f.reason || ''} onChange={(e) => setFlags((prev) => prev.map((row) => (row.key === f.key ? { ...row, reason: e.target.value } : row)))} placeholder="reason" style={{ marginLeft: 8 }} />
            <button onClick={() => save(f)} style={{ marginLeft: 8 }}>Save</button>
          </li>
        ))}
      </ul>
    </Layout>
  )
}
