import { useEffect, useState } from 'react'
import Modal from './Modal.jsx'

// Shows rows of the card_ledger table: block number, the hash linking to the previous row, and its own hash.
export default function HistoryModal({ title, load, showCard = false, onClose }) {
  const [entries, setEntries] = useState(null)
  const [error, setError] = useState('')

  useEffect(() => {
    load().then(setEntries).catch((err) => setError(err.message))
  }, [])

  return (
    <Modal title={title} onClose={onClose} wide>
      <p className="muted small">
        Read from <code>card_ledger</code> in MySQL. Rows can only be added, never changed.
        Each row's hash includes the previous row's hash, so editing an old row breaks the chain.
      </p>
      {error && <div className="error">{error}</div>}
      {entries === null && !error && <p className="muted">Loading…</p>}
      {entries?.length === 0 && <p className="muted">No history yet.</p>}

      <ol className="timeline">
        {entries?.map((e, i) => {
          const d = parse(e.details)
          return (
            <li key={e.id} className="entry">
              <span className={`badge badge-${e.action.toLowerCase()}`}>{e.action}</span>
              <div className="entry-body">
                <div className="entry-text">
                  <strong>{e.actor}</strong> {describe(e.action, d)}
                  {showCard && <span className="muted"> · card #{e.cardId}</span>}
                </div>
                <div className="entry-meta">
                  <span>{formatDate(e.createdAt)}</span>
                  <span>Block #{e.id}</span>
                  <span title={e.prevHash || 'First row of the ledger'}>prev <code className="hash">{shortHash(e.prevHash)}</code></span>
                  <span title={e.hash}>hash <code className="hash">{shortHash(e.hash)}</code></span>
                </div>
              </div>
            </li>
          )
        })}
      </ol>
    </Modal>
  )
}

// "a3f9…1c07" instead of 64 characters (hover shows the full value)
function shortHash(hash) {
  return hash ? `${hash.slice(0, 8)}…${hash.slice(-4)}` : 'genesis'
}

function parse(details) {
  try { return details ? JSON.parse(details) : {} } catch { return { raw: details } }
}

// Turns a ledger row into a readable sentence
function describe(action, d) {
  const t = d.title ? `“${d.title}”` : 'the card'
  switch (action) {
    case 'CREATE': return <>created {t}{d.column && <> in <b>{d.column}</b></>}{d.assignee && <>, assigned to <b>{d.assignee}</b></>}</>
    case 'UPDATE': return d.oldTitle
      ? <>renamed “{d.oldTitle}” to {t}{d.descriptionChanged && ' and edited the description'}</>
      : <>edited the description of {t}</>
    case 'MOVE': return d.from === d.to
      ? <>reordered {t} in <b>{d.to}</b></>
      : <>moved {t} from <b>{d.from}</b> to <b>{d.to}</b></>
    case 'ASSIGN': return d.to
      ? <>assigned {t} to <b>{d.to}</b>{d.from && <> (was {d.from})</>}</>
      : <>unassigned {t}{d.from && <> (was {d.from})</>}</>
    case 'DELETE': return <>deleted {t}{d.reason && <> ({d.reason})</>}</>
    default: return d.raw || ''
  }
}

function formatDate(value) {
  if (!value) return ''
  return new Date(value).toLocaleString([], { dateStyle: 'medium', timeStyle: 'medium' })
}
