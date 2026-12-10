import { attendanceLines } from './attendance.ts'
import { paymentConfirmationMessage } from '../public-booking/payment-confirmation.ts'
import { calendarEventBody } from './google-calendar.ts'

const physical = { mode: 'presencial', unitName: 'Academia YouFit Santíssimo', unitAddress: 'Estr. dos Sete Riachos, 50' }
Deno.test('physical attendance identifies the academy consulting room and address in both WhatsApp and Calendar', () => {
  const message = paymentConfirmationMessage({ ...physical, patient: {name:'Ana',email:'ana@example.com',phone:'21999999999',age:28,birth_date:'1998-05-12'}, startsAt:'2026-12-04T10:00:00Z' })
  const calendar = calendarEventBody({ ...physical, reservationId:'r1', patientName:'Ana', originLabel:'Origem da consulta: Loja que indicou', startsAt:'2026-12-04T10:00:00Z',endsAt:'2026-12-04T10:45:00Z' })
  for (const text of [message, calendar.description, attendanceLines(physical).join('\n')]) {
    if (!text.includes('Consultório na Academia YouFit Santíssimo') || !text.includes('Endereço: Estr. dos Sete Riachos, 50') || text.includes('Zoom')) throw new Error('incorrect physical attendance details')
  }
  if (!calendar.description.includes('Origem da consulta: Loja que indicou')) throw new Error('lost referral origin')
  if (!calendar.location.includes(physical.unitAddress)) throw new Error('missing Calendar location')
})

Deno.test('online attendance hides all physical location data and uses Zoom', () => {
  const details = attendanceLines({...physical,mode:'online'}).join('\n')
  if (details !== 'Plataforma: Zoom') throw new Error('expected online platform only')
  const calendar = calendarEventBody({...physical,mode:'online',reservationId:'r2',patientName:'Ana',originLabel:'Origem da consulta: Agendamento direto — link do nutricionista',startsAt:'2026-12-04T10:00:00Z',endsAt:'2026-12-04T10:45:00Z'})
  if (calendar.location !== 'Plataforma Zoom' || calendar.description.includes(physical.unitAddress)) throw new Error('incorrect online Calendar location')
})

Deno.test('legacy physical bookings without a location use a truthful fallback', () => {
  const lines = attendanceLines({mode:'presencial'}).join('\n')
  if (lines !== 'Local de atendimento: Consultório na academia\nEndereço: A confirmar') throw new Error('incorrect fallback')
})
