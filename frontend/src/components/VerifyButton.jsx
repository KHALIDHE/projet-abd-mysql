import { useState } from 'react'
import { api } from '../api.js'

// Asks the backend to run the verify_card_ledger stored procedure and shows the result.
// The button runs a QUICK check (rows added since the last check); the popup offers a FULL check.
export default function VerifyButton() {
  const [result, setResult] = useState(null)
  const [busy, setBusy] = useState(false)

  async function verify(full = false) {
    setBusy(true)
    try {
      setResult(await api.verify(full))
    } catch (err) {
      setResult({ valid: false, message: err.message })
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className="verify">
      <button className="btn btn-verify" onClick={() => verify(false)} disabled={busy}>
        {busy ? 'Verifying…' : '🔒 Verify ledger'}
      </button>
      {result && (
        <div className={`verify-pop ${result.valid ? 'ok' : 'bad'}`}>
          <div className="verify-pop-head">
            <strong>{result.valid ? '✓ Ledger intact' : '✗ Verification failed'}</strong>
            <button className="icon-btn" onClick={() => setResult(null)} aria-label="Close">✕</button>
          </div>
          <div>{result.message}</div>
          {result.valid && (
            <div className="muted small">
              {result.full ? 'Full check' : 'Quick check'} · {result.totalRows} rows in the ledger
            </div>
          )}
          {!result.full && (
            <button className="link small" onClick={() => verify(true)} disabled={busy}>
              {busy ? 'Checking every row…' : 'Run a full check (every row)'}
            </button>
          )}
        </div>
      )}
    </div>
  )
}
