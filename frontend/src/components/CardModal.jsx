import { useState } from 'react'
import { api } from '../api.js'
import Modal from './Modal.jsx'

// Card details: edit title/description, assign, delete, open its ledger history.
export default function CardModal({ card, users, onClose, onChanged, onShowHistory }) {
  const [title, setTitle] = useState(card.title)
  const [description, setDescription] = useState(card.description || '')
  const [assigneeId, setAssigneeId] = useState(card.assigneeId ?? '')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)

  const textChanged = title.trim() !== card.title || (description || null) !== (card.description || null)
  const assigneeChanged = String(assigneeId) !== String(card.assigneeId ?? '')

  async function save() {
    if (!title.trim()) return setError('Title cannot be empty.')
    setBusy(true)
    setError('')
    try {
      // Each change is its own ledger entry: UPDATE and/or ASSIGN
      if (textChanged) await api.updateCard(card.id, title.trim(), description || null)
      if (assigneeChanged) await api.assignCard(card.id, assigneeId === '' ? null : Number(assigneeId))
      await onChanged()
      onClose()
    } catch (err) {
      setError(err.message)
    } finally {
      setBusy(false)
    }
  }

  async function remove() {
    if (!confirm('Delete this card? Its history stays in the ledger forever.')) return
    setBusy(true)
    try {
      await api.deleteCard(card.id)
      await onChanged()
      onClose()
    } catch (err) {
      setError(err.message)
      setBusy(false)
    }
  }

  return (
    <Modal title={`Card #${card.id}`} onClose={onClose}>
      <label>Title
        <input value={title} maxLength={200} onChange={(e) => setTitle(e.target.value)} />
      </label>
      <label>Description
        <textarea rows={4} value={description} maxLength={2000} onChange={(e) => setDescription(e.target.value)} />
      </label>
      <label>Assigned to
        <select value={assigneeId} onChange={(e) => setAssigneeId(e.target.value)}>
          <option value="">Nobody</option>
          {users.map((u) => <option key={u.id} value={u.id}>{u.username}</option>)}
        </select>
      </label>

      {error && <div className="error">{error}</div>}

      <div className="modal-actions">
        <button className="btn btn-danger" onClick={remove} disabled={busy}>Delete</button>
        <button className="btn" onClick={onShowHistory}>History</button>
        <span className="spacer" />
        <button className="btn btn-ghost" onClick={onClose}>Cancel</button>
        <button className="btn btn-primary" onClick={save} disabled={busy || (!textChanged && !assigneeChanged)}>Save</button>
      </div>
    </Modal>
  )
}
