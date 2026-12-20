import { useEffect, useState } from 'react'
import { api } from '../api.js'

// List of my boards + form to create a new one.
export default function BoardsPage({ onOpen }) {
  const [boards, setBoards] = useState(null)
  const [name, setName] = useState('')
  const [error, setError] = useState('')

  async function load() {
    try {
      setBoards(await api.boards())
    } catch (err) {
      setError(err.message)
    }
  }

  useEffect(() => { load() }, [])

  async function create(e) {
    e.preventDefault()
    if (!name.trim()) return
    try {
      const board = await api.createBoard(name.trim())
      setName('')
      onOpen(board.id)
    } catch (err) {
      setError(err.message)
    }
  }

  async function remove(board) {
    if (!confirm(`Delete board "${board.name}" and all its cards? Their history stays in the ledger.`)) return
    try {
      await api.deleteBoard(board.id)
      load()
    } catch (err) {
      setError(err.message)
    }
  }

  return (
    <div className="boards-page">
      <h2>My boards</h2>
      {error && <div className="error">{error}</div>}

      <form className="new-board" onSubmit={create}>
        <input placeholder="New board name, e.g. Final project" value={name}
               onChange={(e) => setName(e.target.value)} maxLength={100} />
        <button className="btn btn-primary" disabled={!name.trim()}>Create board</button>
      </form>

      {boards === null && <p className="muted">Loading…</p>}
      {boards?.length === 0 && <p className="muted">No boards yet. Create your first one above.</p>}

      <div className="board-grid">
        {boards?.map((b) => (
          <div key={b.id} className="board-tile" onClick={() => onOpen(b.id)}>
            <span className="board-tile-name">{b.name}</span>
            <button className="icon-btn" title="Delete board"
                    onClick={(e) => { e.stopPropagation(); remove(b) }}>✕</button>
          </div>
        ))}
      </div>
    </div>
  )
}
