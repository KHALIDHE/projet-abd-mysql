import { useSortable } from '@dnd-kit/sortable'
import { CSS } from '@dnd-kit/utilities'

// How a card looks (used in the column and in the drag preview)
export function CardView({ card, dragging = false }) {
  return (
    <div className={`card ${dragging ? 'card-dragging' : ''}`}>
      <div className="card-title">{card.title}</div>
      {card.description && <div className="card-desc">{card.description}</div>}
      <div className="card-foot">
        {card.assigneeName
          ? <span className="avatar" title={`Assigned to ${card.assigneeName}`}>{card.assigneeName[0].toUpperCase()}</span>
          : <span className="unassigned">Unassigned</span>}
        <span className="card-id">#{card.id}</span>
      </div>
    </div>
  )
}

// A card you can drag (sortable) and click (opens the details popup)
export default function CardItem({ card, onOpen }) {
  const { attributes, listeners, setNodeRef, transform, transition, isDragging } = useSortable({ id: `card-${card.id}` })
  const style = { transform: CSS.Transform.toString(transform), transition, opacity: isDragging ? 0.35 : 1 }

  return (
    <div ref={setNodeRef} style={style} {...attributes} {...listeners} onClick={onOpen}>
      <CardView card={card} />
    </div>
  )
}
