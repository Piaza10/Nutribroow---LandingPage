import { calendarEventBody } from './google-calendar.ts'

Deno.test('preserves literal referral characters in Calendar HTML descriptions', () => {
  const event = calendarEventBody({ reservationId: 'r1', patientName: 'Ana', mode: 'online', partnerName: 'Gym & Saúde', startsAt: '2026-12-04T10:00:00Z', endsAt: '2026-12-04T10:45:00Z', referrerName: 'João <Professor>', referrerAcademy: '<a href="https://example.com">Gym</a>' })
  if (event.description !== 'Origem: Gym &amp; Saúde\nPlataforma: Zoom\nIndicado por: João &lt;Professor&gt;\nAcademia: &lt;a href=&quot;https://example.com&quot;&gt;Gym&lt;/a&gt;') throw new Error('expected escaped Calendar description')
})

Deno.test('adds the partner origin to an online appointment event', () => {
  const event = calendarEventBody({
    reservationId: '3e1c0e56-4f3a-4d17-b75c-52c7d2de7a73',
    patientName: 'Ana Silva',
    mode: 'online',
    partnerName: 'Team Caetano',
    referrerName: 'João Professor',
    referrerAcademy: 'YouFit Santíssimo',
    startsAt: '2026-10-01T15:00:00.000Z',
    endsAt: '2026-10-01T15:45:00.000Z',
  })

  if (event.summary !== 'Consulta Nutri Broow — online') throw new Error('expected online summary')
  if (!event.description.includes('Origem: Team Caetano\n') || !event.description.includes('Indicado por: João Professor\nAcademia: YouFit Santíssimo') || !event.description.includes('Plataforma: Zoom')) throw new Error('expected origin, Zoom and referral')
})

Deno.test('marks direct appointments as direct origin', () => {
  const event = calendarEventBody({
    reservationId: '3e1c0e56-4f3a-4d17-b75c-52c7d2de7a73',
    patientName: 'Ana Silva',
    mode: 'online',
    partnerName: null,
    startsAt: '2026-10-01T15:00:00.000Z',
    endsAt: '2026-10-01T15:45:00.000Z',
  })

  if (event.description !== 'Origem: Direta\nPlataforma: Zoom\nIndicado por: Não informado\nAcademia: Não informado') throw new Error('expected direct origin without referral')
})
