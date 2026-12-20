import { useState } from 'react'
import { useDroppable } from '@dnd-kit/core'
import { SortableContext, verticalListSortingStrategy } from '@dnd-kit/sortable'
import CardItem from './CardItem.jsx'

// One column: a drop zone holding a sortable list of cards, plus an "add card" form.
export default function Column({ column, onAddCard, onOpenCard }) {
  const { setNodeRef, isOver } = useDroppable({ id: `col-${column.id}` })
  const [adding, setAdding] = useState(false)
  const [title, setTitle] = useState('')

  function submit(e) {
    e.preventDefault()
    if (!title.trim()) return
    onAddCard(column.id, title.trim())
    setTitle('')
  }

  return (
    <section className={`column column-${column.sortOrder}`}>
      <div className="column-head">
        <span className="column-dot" />
        <h3>{column.name}</h3>
        <span className="count">{column.cards.length}</span>
      </div>

      <SortableContext items={column.cards.map((k) => `card-${k.id}`)} strategy={verticalListSortingStrategy}>
        <div ref={setNodeRef} className={`card-list ${isOver ? 'card-list-over' : ''}`}>
          {column.cards.map((card) => (
            <CardItem key={card.id} card={card} onOpen={() => onOpenCard(card.id)} />
          ))}
          {column.cards.length === 0 && <div className="empty-col">Drop cards here</div>}
        </div>
      </SortableContext>

      {adding ? (
        <form className="add-card" onSubmit={submit}>
          <input autoFocus placeholder="Card title" value={title} maxLength={200}
                 onChange={(e) => setTitle(e.target.value)}
                 onKeyDown={(e) => e.key === 'Escape' && setAdding(false)} />
          <div className="row">
            <button className="btn btn-primary" disabled={!title.trim()}>Add</button>
            <button type="button" className="btn btn-ghost" onClick={() => { setAdding(false); setTitle('') }}>Cancel</button>
          </div>
        </form>
      ) : (
        <button className="add-card-btn" onClick={() => setAdding(true)}>+ Add a card</button>
      )}
    </section>
  )
}
