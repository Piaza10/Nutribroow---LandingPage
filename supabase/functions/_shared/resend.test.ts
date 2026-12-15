import { createWhatsAppConfirmationLink, formatFollowUpPlan, sendConfirmationEmail } from './resend.ts'

const input = {
  reservationId: 'reservation-1',
  email: 'ana@example.com',
  patientName: 'Ana <Silva>',
  phone: '(21) 98888-7777',
  birthDate: '1994-05-15',
  age: 32,
  planCode: 'consulta_mensal',
  mode: 'online',
  unitName: 'Consultório próprio',
  originLabel: 'Origem da consulta: Labudega loja 1',
  referrerName: 'João <Professor>',
  startsAt: '2026-10-01T15:00:00.000Z',
  endsAt: '2026-10-01T15:45:00.000Z',
}

Deno.test('includes escaped physical address in both emails and their WhatsApp links', async () => {
  const originalFetch = globalThis.fetch
  const settings = { RESEND_API_KEY:'test', RESEND_FROM_EMAIL:'Nutri <test@example.com>', CLINIC_NOTIFICATION_EMAIL:'clinic@example.com', NUTRITIONIST_WHATSAPP:'5521980966678' }
  const previous = Object.fromEntries(Object.keys(settings).map(key=>[key,Deno.env.get(key)]))
  const payloads: Array<{html:string;text:string}> = []
  for (const [key,value] of Object.entries(settings)) Deno.env.set(key,value)
  globalThis.fetch = (async (_resource, init) => {
    payloads.push(JSON.parse(String(init?.body)))
    return new Response(JSON.stringify({id:`email-${payloads.length}`}),{status:201})
  }) as typeof fetch
  try {
    await sendConfirmationEmail({...input,mode:'presencial',unitName:'Academia <Saúde>',unitAddress:'Rua A & B, 50'})
    if (payloads.length!==2) throw new Error('expected both recipients')
    for (const payload of payloads) {
      if (!payload.text.includes('Local de atendimento: Consultório na Academia <Saúde>') || !payload.text.includes('Endereço: Rua A & B, 50')) throw new Error('missing physical text')
      if (!payload.html.includes('Academia &lt;Saúde&gt;') || !payload.html.includes('Rua A &amp; B, 50')) throw new Error('missing escaped address')
      const message=new URL(payload.text.match(/https:\/\/wa\.me\/\S+/)![0]).searchParams.get('text')!
      if (!message.includes('Endereço: Rua A & B, 50') || message.includes('Plataforma: Zoom')) throw new Error('incorrect physical WhatsApp link')
    }
  } finally {
    globalThis.fetch=originalFetch
    for (const [key,value] of Object.entries(previous)) { if(value===undefined) Deno.env.delete(key); else Deno.env.set(key,value) }
  }
})

Deno.test('sends patient and clinic confirmations with appointment unit', async () => {
  const originalFetch = globalThis.fetch
  const originalKey = Deno.env.get('RESEND_API_KEY')
  const originalFrom = Deno.env.get('RESEND_FROM_EMAIL')
  const originalClinicEmail = Deno.env.get('CLINIC_NOTIFICATION_EMAIL')
  const originalWhatsApp = Deno.env.get('NUTRITIONIST_WHATSAPP')
  const captured: Request[] = []
  Deno.env.set('RESEND_API_KEY', 're_test_key')
  Deno.env.set('RESEND_FROM_EMAIL', 'Nutri Broow <agendamento@nutribroow.com>')
  Deno.env.set('CLINIC_NOTIFICATION_EMAIL', 'clinica@example.com')
  Deno.env.set('NUTRITIONIST_WHATSAPP', '(21) 98096-6678')
  globalThis.fetch = (async (resource, init) => {
    captured.push(new Request(resource, init))
    return new Response(JSON.stringify({ id: `email-${captured.length}` }), { status: 201, headers: { 'content-type': 'application/json' } })
  }) as typeof fetch

  try {
    const result = await sendConfirmationEmail(input)
    if (result.id !== 'email-2') throw new Error('expected clinic provider message id')
    if (captured.length !== 2 || captured.some((request) => request.url !== 'https://api.resend.com/emails')) throw new Error('expected two Resend requests')
    if (captured.some((request) => request.headers.get('authorization') !== 'Bearer re_test_key')) throw new Error('expected bearer authorization')
    if (captured[0].headers.get('idempotency-key') !== 'nutri-broow-confirmation-patient-reservation-1') throw new Error('expected patient idempotency key')
    if (captured[1].headers.get('idempotency-key') !== 'nutri-broow-confirmation-clinic-reservation-1') throw new Error('expected clinic idempotency key')
    const patientPayload = await captured[0].json() as { to: string[]; html: string; text: string }
    const clinicPayload = await captured[1].json() as { to: string[]; html: string; text: string }
    if (patientPayload.to[0] !== input.email) throw new Error('expected patient recipient')
    if (!patientPayload.html.includes('Ana &lt;Silva&gt;')) throw new Error('expected escaped patient name')
    if (!patientPayload.text.includes('Plataforma: Zoom') || patientPayload.text.includes('Unidade: Consultório próprio')) throw new Error('expected Zoom for patient')
    if (!patientPayload.text.includes('Telefone: (21) 98888-7777')) throw new Error('expected patient phone for patient')
    if (!patientPayload.text.includes('Nascimento: 15/05/1994')) throw new Error('expected birth date for patient')
    if (!patientPayload.text.includes('Idade: 32 anos')) throw new Error('expected age for patient')
    if (!patientPayload.text.includes('Plano de acompanhamento: Consulta Mensal (30 dias)')) throw new Error('expected follow-up plan for patient')
    if (!patientPayload.html.includes('Clique no link abaixo para confirmar a consulta')) throw new Error('expected WhatsApp CTA for patient')
    if (!patientPayload.html.includes('https://wa.me/5521980966678?text=')) throw new Error('expected normalized WhatsApp link')
    if (clinicPayload.to[0] !== 'clinica@example.com') throw new Error('expected clinic recipient')
    for (const payload of [patientPayload, clinicPayload]) {
      if (!payload.text.includes('Encaminhado por: João <Professor>') || payload.text.includes('Academia:')) throw new Error('missing referrer text')
      if (!payload.html.includes('João &lt;Professor&gt;') || payload.html.includes('Academia:')) throw new Error('missing escaped referrer HTML')
      const link = payload.text.match(/https:\/\/wa\.me\/\S+/)?.[0]
      const message = new URL(link!).searchParams.get('text')!
      if (!message.includes('Origem da consulta: link de unidade') || message.includes('Labudega loja 1') || !message.includes('Encaminhado por: João <Professor>') || message.includes('Academia:')) throw new Error('missing private origin/referrer in WhatsApp link')
    }
    if (patientPayload.text.replace(/https:\/\/wa\.me\/\S+/, '').includes('Origem da consulta:')) throw new Error('patient email body must omit origin')
    if (!clinicPayload.text.includes('Origem da consulta: 1') || !clinicPayload.html.includes('Origem da consulta: 1')) throw new Error('clinic email must display origin')
    if (!clinicPayload.text.includes('Plataforma: Zoom') || clinicPayload.text.includes('Unidade: Consultório próprio')) throw new Error('expected Zoom for clinic')
    if (!clinicPayload.text.includes('Telefone: (21) 98888-7777')) throw new Error('expected patient phone for clinic')
    if (!clinicPayload.text.includes('Nascimento: 15/05/1994')) throw new Error('expected birth date for clinic')
    if (!clinicPayload.text.includes('Idade: 32 anos')) throw new Error('expected age for clinic')
    if (!clinicPayload.text.includes('Plano de acompanhamento: Consulta Mensal (30 dias)')) throw new Error('expected follow-up plan for clinic')
    if (!clinicPayload.html?.includes('Clique no link abaixo para confirmar a consulta')) throw new Error('expected WhatsApp CTA for clinic')
    if (!clinicPayload.text.includes('quinta-feira, 1 de outubro de 2026 às 12:00')) throw new Error('expected Sao Paulo date and time')
  } finally {
    globalThis.fetch = originalFetch
    if (originalKey === undefined) Deno.env.delete('RESEND_API_KEY'); else Deno.env.set('RESEND_API_KEY', originalKey)
    if (originalFrom === undefined) Deno.env.delete('RESEND_FROM_EMAIL'); else Deno.env.set('RESEND_FROM_EMAIL', originalFrom)
    if (originalClinicEmail === undefined) Deno.env.delete('CLINIC_NOTIFICATION_EMAIL'); else Deno.env.set('CLINIC_NOTIFICATION_EMAIL', originalClinicEmail)
    if (originalWhatsApp === undefined) Deno.env.delete('NUTRITIONIST_WHATSAPP'); else Deno.env.set('NUTRITIONIST_WHATSAPP', originalWhatsApp)
  }
})

Deno.test('does not include the API key when Resend rejects a request', async () => {
  const originalFetch = globalThis.fetch
  const originalKey = Deno.env.get('RESEND_API_KEY')
  const originalFrom = Deno.env.get('RESEND_FROM_EMAIL')
  const originalClinicEmail = Deno.env.get('CLINIC_NOTIFICATION_EMAIL')
  const originalWhatsApp = Deno.env.get('NUTRITIONIST_WHATSAPP')
  Deno.env.set('RESEND_API_KEY', 're_secret_that_must_not_leak')
  Deno.env.set('RESEND_FROM_EMAIL', 'Nutri Broow <agendamento@nutribroow.com>')
  Deno.env.set('CLINIC_NOTIFICATION_EMAIL', 'clinica@example.com')
  Deno.env.set('NUTRITIONIST_WHATSAPP', '5521980966678')
  globalThis.fetch = (async () => new Response('invalid', { status: 422 })) as typeof fetch

  try {
    let message = ''
    try { await sendConfirmationEmail(input) } catch (error) { message = error instanceof Error ? error.message : String(error) }
    if (message !== 'resend_email_422') throw new Error(`unexpected error: ${message}`)
    if (message.includes('re_secret_that_must_not_leak')) throw new Error('API key leaked')
  } finally {
    globalThis.fetch = originalFetch
    if (originalKey === undefined) Deno.env.delete('RESEND_API_KEY'); else Deno.env.set('RESEND_API_KEY', originalKey)
    if (originalFrom === undefined) Deno.env.delete('RESEND_FROM_EMAIL'); else Deno.env.set('RESEND_FROM_EMAIL', originalFrom)
    if (originalClinicEmail === undefined) Deno.env.delete('CLINIC_NOTIFICATION_EMAIL'); else Deno.env.set('CLINIC_NOTIFICATION_EMAIL', originalClinicEmail)
    if (originalWhatsApp === undefined) Deno.env.delete('NUTRITIONIST_WHATSAPP'); else Deno.env.set('NUTRITIONIST_WHATSAPP', originalWhatsApp)
  }
})

Deno.test('fails the whole confirmation when the professional notification is rejected', async () => {
  const originalFetch = globalThis.fetch
  const originalKey = Deno.env.get('RESEND_API_KEY')
  const originalFrom = Deno.env.get('RESEND_FROM_EMAIL')
  const originalClinicEmail = Deno.env.get('CLINIC_NOTIFICATION_EMAIL')
  const originalWhatsApp = Deno.env.get('NUTRITIONIST_WHATSAPP')
  let calls = 0
  Deno.env.set('RESEND_API_KEY', 're_test_key')
  Deno.env.set('RESEND_FROM_EMAIL', 'Nutri Broow <agendamento@nutribroow.com>')
  Deno.env.set('CLINIC_NOTIFICATION_EMAIL', 'clinica@example.com')
  Deno.env.set('NUTRITIONIST_WHATSAPP', '5521980966678')
  globalThis.fetch = (async () => {
    calls += 1
    return calls === 1
      ? new Response(JSON.stringify({ id: 'patient-message' }), { status: 201, headers: { 'content-type': 'application/json' } })
      : new Response('unavailable', { status: 503 })
  }) as typeof fetch

  try {
    await sendConfirmationEmail(input).then(
      () => { throw new Error('expected professional notification failure') },
      (error) => {
        if (!(error instanceof Error) || error.message !== 'resend_email_503') throw error
      },
    )
    if (calls !== 2) throw new Error('expected both sends to be attempted')
  } finally {
    globalThis.fetch = originalFetch
    if (originalKey === undefined) Deno.env.delete('RESEND_API_KEY'); else Deno.env.set('RESEND_API_KEY', originalKey)
    if (originalFrom === undefined) Deno.env.delete('RESEND_FROM_EMAIL'); else Deno.env.set('RESEND_FROM_EMAIL', originalFrom)
    if (originalClinicEmail === undefined) Deno.env.delete('CLINIC_NOTIFICATION_EMAIL'); else Deno.env.set('CLINIC_NOTIFICATION_EMAIL', originalClinicEmail)
    if (originalWhatsApp === undefined) Deno.env.delete('NUTRITIONIST_WHATSAPP'); else Deno.env.set('NUTRITIONIST_WHATSAPP', originalWhatsApp)
  }
})

Deno.test('builds a URL-encoded WhatsApp confirmation link with normalized Brazilian number', () => {
  const originalWhatsApp = Deno.env.get('NUTRITIONIST_WHATSAPP')
  Deno.env.set('NUTRITIONIST_WHATSAPP', '(21) 98096-6678')
  try {
    const link = createWhatsAppConfirmationLink(input)
    if (!link.startsWith('https://wa.me/5521980966678?text=')) throw new Error('expected normalized wa.me URL')
    const text = new URL(link).searchParams.get('text')
    if (!text?.includes('Paciente: Ana <Silva>')) throw new Error('expected patient name in WhatsApp message')
    if (!text.includes('Telefone: (21) 98888-7777')) throw new Error('expected phone in WhatsApp message')
    if (!text.includes('Nascimento: 15/05/1994')) throw new Error('expected birth date in WhatsApp message')
    if (!text.includes('Plano de acompanhamento: Consulta Mensal (30 dias)')) throw new Error('expected follow-up plan in WhatsApp message')
  } finally {
    if (originalWhatsApp === undefined) Deno.env.delete('NUTRITIONIST_WHATSAPP'); else Deno.env.set('NUTRITIONIST_WHATSAPP', originalWhatsApp)
  }
})

Deno.test('formats the trimestral follow-up plan as 90 days and rejects unknown plans', () => {
  if (formatFollowUpPlan('consulta_trimensal') !== 'Consulta Trimestral (90 dias)') throw new Error('expected trimestral plan label')
  let message = ''
  try { formatFollowUpPlan('plano_invalido') } catch (error) { message = error instanceof Error ? error.message : String(error) }
  if (message !== 'invalid_follow_up_plan') throw new Error(`unexpected error: ${message}`)
})

Deno.test('requires the professional WhatsApp number to be configured as a secret', () => {
  const originalWhatsApp = Deno.env.get('NUTRITIONIST_WHATSAPP')
  Deno.env.delete('NUTRITIONIST_WHATSAPP')
  try {
    let message = ''
    try { createWhatsAppConfirmationLink(input) } catch (error) { message = error instanceof Error ? error.message : String(error) }
    if (message !== 'resend_whatsapp_config') throw new Error(`unexpected error: ${message}`)
  } finally {
    if (originalWhatsApp === undefined) Deno.env.delete('NUTRITIONIST_WHATSAPP'); else Deno.env.set('NUTRITIONIST_WHATSAPP', originalWhatsApp)
  }
})

Deno.test('rejects an operational email fallback to protect patient data', async () => {
  const originalClinicEmail = Deno.env.get('CLINIC_NOTIFICATION_EMAIL')
  const originalAlertEmail = Deno.env.get('EMAIL_ALERT_TO')
  const originalKey = Deno.env.get('RESEND_API_KEY')
  const originalFrom = Deno.env.get('RESEND_FROM_EMAIL')
  Deno.env.delete('CLINIC_NOTIFICATION_EMAIL')
  Deno.env.set('EMAIL_ALERT_TO', 'monitor@example.com')
  Deno.env.set('RESEND_API_KEY', 're_test_key')
  Deno.env.set('RESEND_FROM_EMAIL', 'Nutri Broow <agendamento@nutribroow.com>')
  try {
    let message = ''
    try { await sendConfirmationEmail(input) } catch (error) { message = error instanceof Error ? error.message : String(error) }
    if (message !== 'resend_clinic_recipient_config') throw new Error(`unexpected error: ${message}`)
  } finally {
    if (originalClinicEmail === undefined) Deno.env.delete('CLINIC_NOTIFICATION_EMAIL'); else Deno.env.set('CLINIC_NOTIFICATION_EMAIL', originalClinicEmail)
    if (originalAlertEmail === undefined) Deno.env.delete('EMAIL_ALERT_TO'); else Deno.env.set('EMAIL_ALERT_TO', originalAlertEmail)
    if (originalKey === undefined) Deno.env.delete('RESEND_API_KEY'); else Deno.env.set('RESEND_API_KEY', originalKey)
    if (originalFrom === undefined) Deno.env.delete('RESEND_FROM_EMAIL'); else Deno.env.set('RESEND_FROM_EMAIL', originalFrom)
  }
})

Deno.test('prefixes Brazil country code when the local DDD is 55', () => {
  const originalWhatsApp = Deno.env.get('NUTRITIONIST_WHATSAPP')
  Deno.env.set('NUTRITIONIST_WHATSAPP', '(55) 99999-9999')
  try {
    const link = createWhatsAppConfirmationLink(input)
    if (!link.startsWith('https://wa.me/5555999999999?text=')) throw new Error('expected country code plus DDD 55')
  } finally {
    if (originalWhatsApp === undefined) Deno.env.delete('NUTRITIONIST_WHATSAPP'); else Deno.env.set('NUTRITIONIST_WHATSAPP', originalWhatsApp)
  }
})
