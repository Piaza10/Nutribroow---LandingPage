import type { BookingMode } from './types'

export function attendanceDetails(mode: BookingMode, location: { unitName?: string | null; unitAddress?: string | null }) {
  if (mode === 'online') return ['Plataforma: Zoom']
  const name = location.unitName?.trim()
  return [
    `Local de atendimento: ${name ? (/^consultório/i.test(name) ? name : `Consultório na ${name}`) : 'Consultório na academia'}`,
    `Endereço: ${location.unitAddress?.trim() || 'A confirmar'}`,
  ]
}
