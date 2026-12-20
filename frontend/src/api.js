// All calls to the Spring Boot backend go through this file.
const BASE_URL = import.meta.env.VITE_API_URL || 'http://localhost:8081/api'

const TOKEN_KEY = 'kanban_token'
const USER_KEY = 'kanban_user'

export const session = {
  get token() { return localStorage.getItem(TOKEN_KEY) },
  get username() { return localStorage.getItem(USER_KEY) },
  save(token, username) {
    localStorage.setItem(TOKEN_KEY, token)
    localStorage.setItem(USER_KEY, username)
  },
  clear() {
    localStorage.removeItem(TOKEN_KEY)
    localStorage.removeItem(USER_KEY)
  },
}

// Called when the token is missing or expired (set by App)
let onUnauthorized = () => {}
export function setUnauthorizedHandler(fn) { onUnauthorized = fn }

async function request(method, path, body) {
  const headers = { 'Content-Type': 'application/json' }
  if (session.token) headers.Authorization = `Bearer ${session.token}`

  let res
  try {
    res = await fetch(BASE_URL + path, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
    })
  } catch {
    throw new Error('Cannot reach the server. Is the backend running?')
  }

  if (res.status === 401 && !path.startsWith('/auth/')) {
    onUnauthorized()
    throw new Error('Your session expired. Log in again.')
  }
  if (res.status === 204) return null

  const data = await res.json().catch(() => null)
  if (!res.ok) throw new Error(data?.error || `Request failed (${res.status})`)
  return data
}

export const api = {
  register: (username, password) => request('POST', '/auth/register', { username, password }),
  login: (username, password) => request('POST', '/auth/login', { username, password }),

  users: () => request('GET', '/users'),

  boards: () => request('GET', '/boards'),
  createBoard: (name) => request('POST', '/boards', { name }),
  board: (id) => request('GET', `/boards/${id}`),
  deleteBoard: (id) => request('DELETE', `/boards/${id}`),
  boardHistory: (id) => request('GET', `/boards/${id}/history`),

  createCard: (boardId, card) => request('POST', `/boards/${boardId}/cards`, card),
  updateCard: (id, title, description) => request('PUT', `/cards/${id}`, { title, description }),
  moveCard: (id, columnId, position) => request('PUT', `/cards/${id}/move`, { columnId, position }),
  assignCard: (id, assigneeId) => request('PUT', `/cards/${id}/assign`, { assigneeId }),
  deleteCard: (id) => request('DELETE', `/cards/${id}`),
  cardHistory: (id) => request('GET', `/cards/${id}/history`),

  verify: (full = false) => request('GET', `/ledger/verify${full ? '?full=true' : ''}`),
}
