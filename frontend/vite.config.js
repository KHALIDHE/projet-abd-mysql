import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

// Dev server on port 5173 (the address allowed by the backend's CORS setting)
export default defineConfig({
  plugins: [react()],
  server: { port: 5173, strictPort: true },
})
