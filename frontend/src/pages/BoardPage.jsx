import { useEffect, useRef, useState } from 'react'
import {
  DndContext, DragOverlay, PointerSensor, KeyboardSensor, closestCorners, useSensor, useSensors,
} from '@dnd-kit/core'
import { arrayMove, sortableKeyboardCoordinates } from '@dnd-kit/sortable'
import { api } from '../api.js'
import Column from '../components/Column.jsx'
import { CardView } from '../components/CardItem.jsx'
import CardModal from '../components/CardModal.jsx'
import HistoryModal from '../components/HistoryModal.jsx'

// Drag-and-drop ids: cards are "card-<id>", columns are "col-<id>"
const cardKey = (id) => `card-${id}`
const isColumnKey = (key) => String(key).startsWith('col-')

export default function BoardPage({ boardId, onBack }) {
  const [board, setBoard] = useState(null)
  const [columns, setColumns] = useState([])
  const [users, setUsers] = useState([])
  const [error, setError] = useState('')
  const [activeCard, setActiveCard] = useState(null)   // card being dragged
  const [openCardId, setOpenCardId] = useState(null)   // card shown in the popup
  const [history, setHistory] = useState(null)         // { title, load } for the history popup
  const dragStart = useRef(null)                       // where the dragged card started

  // Small mouse movement needed before a drag starts, so a simple click opens the card
  const sensors = useSensors(
    useSensor(PointerSensor, { activationConstraint: { distance: 6 } }),
    useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }),
  )

  async function load() {
    try {
      const data = await api.board(boardId)
      setBoard(data)
      setColumns(data.columns)
      setError('')
    } catch (err) {
      setError(err.message)
    }
  }

  useEffect(() => {
    load()
    api.users().then(setUsers).catch(() => {})
  }, [boardId])

  function columnIdOf(key, cols = columns) {
    if (isColumnKey(key)) return Number(String(key).slice(4))
    return cols.find((c) => c.cards.some((k) => cardKey(k.id) === key))?.id
  }

  function onDragStart({ active }) {
    const colId = columnIdOf(active.id)
    const col = columns.find((c) => c.id === colId)
    const index = col.cards.findIndex((k) => cardKey(k.id) === active.id)
    dragStart.current = { colId, index }
    setActiveCard(col.cards[index])
  }

  // While dragging over another column, move the card there in the screen state
  function onDragOver({ active, over }) {
    if (!over) return
    const fromId = columnIdOf(active.id)
    const toId = columnIdOf(over.id)
    if (!fromId || !toId || fromId === toId) return

    setColumns((cols) => {
      const from = cols.find((c) => c.id === fromId)
      const to = cols.find((c) => c.id === toId)
      const card = from.cards.find((k) => cardKey(k.id) === active.id)
      if (!card) return cols
      let index = isColumnKey(over.id) ? to.cards.length : to.cards.findIndex((k) => cardKey(k.id) === over.id)
      if (index < 0) index = to.cards.length
      return cols.map((c) => {
        if (c.id === fromId) return { ...c, cards: c.cards.filter((k) => k.id !== card.id) }
        if (c.id === toId) return { ...c, cards: [...c.cards.slice(0, index), { ...card, columnId: toId }, ...c.cards.slice(index)] }
        return c
      })
    })
  }

  // On drop: finish the reorder, then tell the backend (which writes a MOVE row in the ledger)
  async function onDragEnd({ active, over }) {
    setActiveCard(null)
    const start = dragStart.current
    dragStart.current = null
    if (!start || !over) return load()

    const colId = columnIdOf(active.id)
    let cols = columns
    if (colId === columnIdOf(over.id) && !isColumnKey(over.id)) {
      const col = cols.find((c) => c.id === colId)
      const oldIndex = col.cards.findIndex((k) => cardKey(k.id) === active.id)
      const newIndex = col.cards.findIndex((k) => cardKey(k.id) === over.id)
      if (oldIndex !== newIndex) {
        cols = cols.map((c) => (c.id === colId ? { ...c, cards: arrayMove(c.cards, oldIndex, newIndex) } : c))
        setColumns(cols)
      }
    }

    const finalIndex = cols.find((c) => c.id === colId).cards.findIndex((k) => cardKey(k.id) === active.id)
    if (colId === start.colId && finalIndex === start.index) return

    const cardId = Number(String(active.id).slice(5))
    try {
      await api.moveCard(cardId, colId, finalIndex)
    } catch (err) {
      setError(err.message)
      load()
    }
  }

  async function addCard(columnId, title) {
    try {
      await api.createCard(boardId, { columnId, title })
      load()
    } catch (err) {
      setError(err.message)
    }
  }

  const openCard = columns.flatMap((c) => c.cards).find((k) => k.id === openCardId)

  if (!board) {
    return <div className="board-page">{error ? <div className="error">{error}</div> : <p className="muted">Loading…</p>}</div>
  }

  return (
    <div className="board-page">
      <div className="board-header">
        <button className="btn btn-ghost" onClick={onBack}>← Boards</button>
        <h2>{board.name}</h2>
        <button className="btn"
                onClick={() => setHistory({ title: `History of "${board.name}"`, load: () => api.boardHistory(boardId), showCard: true })}>
          Board history
        </button>
      </div>
      {error && <div className="error">{error}</div>}

      <DndContext sensors={sensors} collisionDetection={closestCorners}
                  onDragStart={onDragStart} onDragOver={onDragOver} onDragEnd={onDragEnd}
                  onDragCancel={() => { setActiveCard(null); load() }}>
        <div className="columns">
          {columns.map((col) => (
            <Column key={col.id} column={col} onAddCard={addCard} onOpenCard={setOpenCardId} />
          ))}
        </div>
        <DragOverlay>{activeCard ? <CardView card={activeCard} dragging /> : null}</DragOverlay>
      </DndContext>

      {openCard && (
        <CardModal
          card={openCard}
          users={users}
          onClose={() => setOpenCardId(null)}
          onChanged={load}
          onShowHistory={() => setHistory({ title: `History of "${openCard.title}"`, load: () => api.cardHistory(openCard.id) })}
        />
      )}
      {history && <HistoryModal {...history} onClose={() => setHistory(null)} />}
    </div>
  )
}
