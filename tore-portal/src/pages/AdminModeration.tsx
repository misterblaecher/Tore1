import { useEffect, useState } from 'react'
import Layout from '../ui/Layout'
import UsefulPoints from '../ui/UsefulPoints'
import { api } from '../lib/api'
import { Button, Card, InlineAlert } from '../lib/ui'

type Report = { id: number; targetType: string; targetId: number; reason: string; details?: string | null; status: string; note?: string | null; createdAt: string; structure?: { slug: string; name: string } | null }

export default function AdminModeration() {
  const [items, setItems] = useState<Report[]>([])
  const [status, setStatus] = useState('OPEN')
  const [error, setError] = useState<string | null>(null)

  const load = async () => setItems((await api<{ items: Report[] }>(`/admin/reports?status=${status}`)).items)
  useEffect(() => {
    setError(null)
    load().catch((e: any) => setError(e?.message ?? 'Chargement impossible'))
  }, [status])

  async function close(report: Report, next: 'RESOLVED' | 'DISMISSED') {
    const note = window.prompt('Note de suivi (facultatif)')
    if (note === null) return
    setError(null)
    try {
      await api(`/admin/reports/${report.id}`, { method: 'PATCH', body: JSON.stringify({ status: next, note }) })
      await load()
    } catch (e: any) {
      setError(e?.message ?? 'Action impossible')
    }
  }

  return (
    <Layout title="Signalements et carte">
      {error ? <InlineAlert tone="error">{error}</InlineAlert> : null}
      <Card>
        <label>Afficher <select value={status} onChange={(e) => setStatus(e.target.value)}><option value="OPEN">À traiter</option><option value="RESOLVED">Traités</option><option value="DISMISSED">Sans suite</option></select></label>
        <ul>
          {items.map((item) => (
            <li key={item.id} style={{ marginBottom: 10 }}>
              <strong>{item.reason}</strong> · {item.structure?.name ?? 'Structure supprimée'} · {item.targetType} n° {item.targetId}
              {item.details ? <div>{item.details}</div> : null}
              {item.note ? <div>Note : {item.note}</div> : null}
              {item.status === 'OPEN' ? <div style={{ display: 'flex', gap: 8, marginTop: 6 }}><Button onClick={() => close(item, 'RESOLVED')}>Traité</Button><Button variant="secondary" onClick={() => close(item, 'DISMISSED')}>Sans suite</Button></div> : null}
            </li>
          ))}
        </ul>
        {items.length === 0 ? <p>Rien ici.</p> : null}
      </Card>
      <UsefulPoints listPath="/map/points" writePath="/admin/map/points" />
    </Layout>
  )
}
