import { calendarEventBody } from './google-calendar.ts'

Deno.test('preserves literal referral characters in Calendar HTML descriptions', () => {
  const event = calendarEventBody({ reservationId: 'r1', patientName: 'Ana', mode: 'online', originLabel: 'Origem da consulta: Gym & Saúde', startsAt: '2026-12-04T10:00:00Z', endsAt: '2026-12-04T10:45:00Z', referrerName: 'João <Professor>' })
  if (event.description !== 'Origem da consulta: Gym &amp; Saúde\nPlataforma: Zoom\nEncaminhado por: João &lt;Professor&gt;') throw new Error('expected escaped Calendar description')
})

Deno.test('adds the partner origin to an online appointment event', () => {
  const event = calendarEventBody({
    reservationId: '3e1c0e56-4f3a-4d17-b75c-52c7d2de7a73',
    patientName: 'Ana Silva',
    mode: 'online',
    originLabel: 'Origem da consulta: Team Caetano',
    referrerName: 'João Professor',
    startsAt: '2026-10-01T15:00:00.000Z',
    endsAt: '2026-10-01T15:45:00.000Z',
  })

  if (event.summary !== 'Consulta Nutri Broow — online') throw new Error('expected online summary')
  if (!event.description.includes('Origem da consulta: Team Caetano\n') || !event.description.includes('Encaminhado por: João Professor') || event.description.includes('Academia:') || !event.description.includes('Plataforma: Zoom')) throw new Error('expected origin, Zoom and referrer')
})

Deno.test('marks direct appointments as direct origin', () => {
  const event = calendarEventBody({
    reservationId: '3e1c0e56-4f3a-4d17-b75c-52c7d2de7a73',
    patientName: 'Ana Silva',
    mode: 'online',
    originLabel: 'Origem da consulta: Agendamento direto — link do nutricionista',
    startsAt: '2026-10-01T15:00:00.000Z',
    endsAt: '2026-10-01T15:45:00.000Z',
  })

  if (event.description !== 'Origem da consulta: Agendamento direto — link do nutricionista\nPlataforma: Zoom\nEncaminhado por: Não informado') throw new Error('expected direct origin without referrer')
})
