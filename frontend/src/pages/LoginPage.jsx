import { useState } from 'react'
import { api, session } from '../api.js'

// One form for both "Log in" and "Create account".
export default function LoginPage({ onLoggedIn }) {
  const [mode, setMode] = useState('login')
  const [username, setUsername] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)

  const isLogin = mode === 'login'

  async function submit(e) {
    e.preventDefault()
    setError('')
    if (username.trim().length < 3) return setError('Username needs at least 3 characters.')
    if (password.length < 6) return setError('Password needs at least 6 characters.')
    setBusy(true)
    try {
      const res = isLogin ? await api.login(username, password) : await api.register(username, password)
      session.save(res.token, res.username)
      onLoggedIn(res.username)
    } catch (err) {
      setError(err.message)
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="auth-page">
      <form className="auth-card" onSubmit={submit}>
        <div className="auth-logo">▦</div>
        <h1>Kanban Ledger</h1>
        <p className="muted">Every card action is sealed in a tamper-evident, hash-chained ledger.</p>

        <label>Username
          <input value={username} onChange={(e) => setUsername(e.target.value)} autoFocus autoComplete="username" />
        </label>
        <label>Password
          <input type="password" value={password} onChange={(e) => setPassword(e.target.value)}
                 autoComplete={isLogin ? 'current-password' : 'new-password'} />
        </label>

        {error && <div className="error">{error}</div>}

        <button className="btn btn-primary btn-block" disabled={busy}>
          {busy ? 'Please wait…' : isLogin ? 'Log in' : 'Create account'}
        </button>
        <button type="button" className="link" onClick={() => { setMode(isLogin ? 'register' : 'login'); setError('') }}>
          {isLogin ? "No account yet? Create one" : 'Already have an account? Log in'}
        </button>
      </form>
    </div>
  )
}
