import { referralLines, type ReferralFields } from './referral.ts'
import { attendanceLines } from './attendance.ts'

type ConfirmationEmailInput = ReferralFields & {
  reservationId: string
  email: string
  patientName: string
  phone: string | null
  birthDate: string | null
  age: number | null
  planCode: string
  mode: string
  originLabel: string
  unitName: string
  unitAddress?: string | null
  startsAt: string
  endsAt: string
}

const escapeHtml = (value: string) => value.replace(/[&<>"']/g, (character) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[character]!)
const formatDateTime = (value: string) => new Intl.DateTimeFormat('pt-BR', { dateStyle: 'full', timeStyle: 'short', timeZone: 'America/Sao_Paulo' }).format(new Date(value))
const formatBirthDate = (value: string | null) => value ? new Intl.DateTimeFormat('pt-BR', { timeZone: 'UTC' }).format(new Date(`${value}T00:00:00Z`)) : 'Não informado'
const display = (value: string | null) => value?.trim() || 'Não informado'
const emailOriginLabel = (value: string) => value.replace(/^Origem da consulta: Labudega loja ([12])$/i, 'Origem da consulta: $1')
const whatsappOriginLabel = (value: string) => /^(Origem da consulta: Agendamento direto|Origem da consulta: Origem não identificada)/i.test(value) ? value : 'Origem da consulta: link de unidade'

export function formatFollowUpPlan(planCode: string) {
  if (planCode === 'consulta_mensal') return 'Consulta Mensal (30 dias)'
  if (planCode === 'consulta_trimensal') return 'Consulta Trimestral (90 dias)'
  throw new Error('invalid_follow_up_plan')
}

export function createWhatsAppConfirmationLink(input: ConfirmationEmailInput) {
  const configuredNumber = Deno.env.get('NUTRITIONIST_WHATSAPP')
  if (!configuredNumber) throw new Error('resend_whatsapp_config')
  const digits = configuredNumber.replace(/\D/g, '')
  const professionalNumber = digits.length === 10 || digits.length === 11
    ? `55${digits}`
    : digits.length === 12 || digits.length === 13 ? digits : ''
  if (!professionalNumber.startsWith('55')) throw new Error('resend_whatsapp_config')
  const birthDate = formatBirthDate(input.birthDate)
  const dateTime = formatDateTime(input.startsAt)
  const followUpPlan = formatFollowUpPlan(input.planCode)
  const message = [
    'Olá! Quero confirmar minha consulta Nutri Broow.',
    `Paciente: ${input.patientName}`,
    `E-mail: ${input.email}`,
    `Telefone: ${display(input.phone)}`,
    `Nascimento: ${birthDate}`,
    `Idade: ${input.age === null ? 'Não informada' : `${input.age} anos`}`,
    `Plano de acompanhamento: ${followUpPlan}`,
    ...attendanceLines(input),
    `Modalidade: ${input.mode}`,
    `Data e horário: ${dateTime}`,
    ...referralLines(input),
    whatsappOriginLabel(input.originLabel),
    `Reserva: ${input.reservationId}`,
  ].join('\n')
  return `https://wa.me/${professionalNumber}?text=${encodeURIComponent(message)}`
}

export async function sendConfirmationEmail(input: ConfirmationEmailInput) {
  const apiKey = Deno.env.get('RESEND_API_KEY')
  const from = Deno.env.get('RESEND_FROM_EMAIL')
  const clinicEmail = Deno.env.get('CLINIC_NOTIFICATION_EMAIL')
  if (!apiKey || !from) throw new Error('resend_config')
  if (!clinicEmail) throw new Error('resend_clinic_recipient_config')

  const patientName = escapeHtml(input.patientName)
  const patientEmail = escapeHtml(input.email)
  const phone = display(input.phone)
  const birthDate = formatBirthDate(input.birthDate)
  const age = input.age === null ? 'Não informada' : `${input.age} anos`
  const followUpPlan = formatFollowUpPlan(input.planCode)
  const mode = escapeHtml(input.mode)
  const dateTime = formatDateTime(input.startsAt)
  const emailInput = { ...input, originLabel: emailOriginLabel(input.originLabel) }
  const whatsappUrl = createWhatsAppConfirmationLink(emailInput)
  const subject = 'Consulta confirmada — Nutri Broow'
  const bookingText = `Paciente: ${input.patientName}\nE-mail: ${input.email}\nTelefone: ${phone}\nNascimento: ${birthDate}\nIdade: ${age}\nPlano de acompanhamento: ${followUpPlan}\nData e horário: ${dateTime}\nModalidade: ${input.mode}\n${attendanceLines(input).join('\n')}\n${referralLines(input).join('\n')}\nDuração: 45 minutos\nReserva: ${input.reservationId}`
  const bookingHtml = `<strong>Paciente:</strong> ${patientName}<br><strong>E-mail:</strong> ${patientEmail}<br><strong>Telefone:</strong> ${escapeHtml(phone)}<br><strong>Nascimento:</strong> ${escapeHtml(birthDate)}<br><strong>Idade:</strong> ${escapeHtml(age)}<br><strong>Plano de acompanhamento:</strong> ${escapeHtml(followUpPlan)}<br><strong>Data e horário:</strong> ${escapeHtml(dateTime)}<br><strong>Modalidade:</strong> ${mode}<br>${attendanceLines(input).map(escapeHtml).join('<br>')}<br>${referralLines(input).map(escapeHtml).join('<br>')}<br><strong>Duração:</strong> 45 minutos<br><strong>Reserva:</strong> ${escapeHtml(input.reservationId)}`
  const clinicBookingText = `${bookingText}\n${emailInput.originLabel}`
  const clinicBookingHtml = `${bookingHtml}<br>${escapeHtml(emailInput.originLabel)}`
  const ctaText = `Clique no link abaixo para confirmar a consulta:\n${whatsappUrl}`
  const ctaHtml = `Clique no link abaixo para confirmar a consulta:<br><a href="${escapeHtml(whatsappUrl)}">Confirmar consulta pelo WhatsApp</a>`
  const patientText = `Olá, ${input.patientName}.\n\nSua consulta Nutri Broow foi confirmada.\n\n${bookingText}\n\n${ctaText}\n\nAté breve!`
  const patientHtml = `<p>Olá, ${patientName}.</p><p>Sua consulta <strong>Nutri Broow</strong> foi confirmada.</p><p>${bookingHtml}</p><p>${ctaHtml}</p><p>Até breve!</p>`
  const clinicText = `Novo agendamento confirmado — Nutri Broow\n\n${clinicBookingText}\n\n${ctaText}`
  const clinicHtml = `<p><strong>Novo agendamento confirmado — Nutri Broow</strong></p><p>${clinicBookingHtml}</p><p>${ctaHtml}</p>`
  const send = async (body: Record<string, unknown>, idempotencyKey: string) => {
    const response = await fetch('https://api.resend.com/emails', {
    method: 'POST',
    headers: {
      authorization: `Bearer ${apiKey}`,
      'content-type': 'application/json',
        'idempotency-key': idempotencyKey,
    },
      body: JSON.stringify(body),
    })
    const payload = await response.json().catch(() => null) as { id?: string } | null
    if (!response.ok || !payload?.id) throw new Error(`resend_email_${response.status}`)
    return payload.id
  }
  await send({ from, to: [input.email], subject, html: patientHtml, text: patientText }, `nutri-broow-confirmation-patient-${input.reservationId}`)
  const clinicMessageId = await send({ from, to: [clinicEmail], subject: `Novo agendamento confirmado — ${input.unitName}`, html: clinicHtml, text: clinicText }, `nutri-broow-confirmation-clinic-${input.reservationId}`)
  return { id: clinicMessageId }
}

export async function sendDeliveryMonitorAlert(input: { to: string; reservationIds: string[] }) {
  const apiKey = Deno.env.get('RESEND_API_KEY')
  const from = Deno.env.get('RESEND_FROM_EMAIL')
  if (!apiKey || !from) throw new Error('resend_config')
  const text = `Foram identificadas ${input.reservationIds.length} confirmações de pagamento sem e-mail de confirmação enviado. IDs internos: ${input.reservationIds.join(', ')}.`
  const response = await fetch('https://api.resend.com/emails', { method: 'POST', headers: { authorization: `Bearer ${apiKey}`, 'content-type': 'application/json' }, body: JSON.stringify({ from, to: [input.to], subject: 'Alerta: confirmação de e-mail pendente', text }) })
  const payload = await response.json().catch(() => null) as { id?: string } | null
  if (!response.ok || !payload?.id) throw new Error(`resend_email_${response.status}`)
  return { id: payload.id }
}
