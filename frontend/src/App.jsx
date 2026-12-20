import { useEffect, useState } from 'react'
import { session, setUnauthorizedHandler } from './api.js'
import LoginPage from './pages/LoginPage.jsx'
import BoardsPage from './pages/BoardsPage.jsx'
import BoardPage from './pages/BoardPage.jsx'
import VerifyButton from './components/VerifyButton.jsx'

// Three screens: login, my boards, one board. No router needed.
export default function App() {
  const [username, setUsername] = useState(session.username)
  const [boardId, setBoardId] = useState(null)

  function logout() {
    session.clear()
    setUsername(null)
    setBoardId(null)
  }

  useEffect(() => setUnauthorizedHandler(logout), [])

  if (!username || !session.token) {
    return <LoginPage onLoggedIn={setUsername} />
  }

  return (
    <div className="app">
      <header className="topbar">
        <button className="brand" onClick={() => setBoardId(null)}>
          <span className="brand-mark">▦</span> Kanban Ledger
        </button>
        <div className="topbar-right">
          <VerifyButton />
          <span className="user-chip">{username}</span>
          <button className="btn btn-ghost" onClick={logout}>Log out</button>
        </div>
      </header>
      <main className="content">
        {boardId
          ? <BoardPage boardId={boardId} onBack={() => setBoardId(null)} />
          : <BoardsPage onOpen={setBoardId} />}
      </main>
    </div>
  )
}
