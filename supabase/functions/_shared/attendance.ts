export type AttendanceFields = { unitName?: string | null; unitAddress?: string | null }

export function attendanceLines(input: AttendanceFields & { mode: string }) {
  if (input.mode === 'online') return ['Plataforma: Zoom']
  const name = input.unitName?.trim()
  return [
    `Local de atendimento: ${name ? (/^consultório/i.test(name) ? name : `Consultório na ${name}`) : 'Consultório na academia'}`,
    `Endereço: ${input.unitAddress?.trim() || 'A confirmar'}`,
  ]
}
