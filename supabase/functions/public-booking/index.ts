import { createClient } from 'npm:@supabase/supabase-js@2'
import { normalizeReferral } from '../_shared/referral.ts'
import { normalizePartnerCode } from '../_shared/partner-code.ts'
import { partnerLocation } from '../_shared/partner-location.ts'
import { paymentConfirmationMessage } from './payment-confirmation.ts'

type PublicError = 'invalid_request' | 'partner_required' | 'partner_not_found' | 'slot_unavailable' | 'configuration_error' | 'service_unavailable'
const json = (body: unknown, status = 200, origin?: string) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json', ...(origin ? { 'access-control-allow-origin': origin, vary: 'Origin' } : {}) } })
const fail = (error: PublicError, status: number, origin?: string) => json({ error }, status, origin)
const allowed = () => (Deno.env.get('ALLOWED_ORIGINS') ?? '').split(',').map((value) => value.trim()).filter(Boolean)
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
const privateLinkToken = /^[0-9a-f]{32}-[0-9]{1,2}$/
const nutritionistWhatsApp = () => Deno.env.get('NUTRITIONIST_WHATSAPP') ?? '5521980966678'

Deno.serve(async (request) => {
  const origin = request.headers.get('origin') ?? ''
  const permitted = allowed().includes(origin)
  if (request.method === 'OPTIONS') return permitted ? new Response(null, { status: 204, headers: { 'access-control-allow-origin': origin, 'access-control-allow-methods': 'POST, OPTIONS', 'access-control-allow-headers': 'content-type, apikey', vary: 'Origin' } }) : new Response(null, { status: 403 })
  if (request.method !== 'POST') return fail('invalid_request', 405, permitted ? origin : undefined)
  if (!permitted) return fail('invalid_request', 403)
  if (Number(request.headers.get('content-length') ?? 0) > 16_384) return fail('invalid_request', 413, origin)
  const url = Deno.env.get('SUPABASE_URL'); const key = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')
  if (!url || !key) return fail('configuration_error', 503, origin)
  let body: Record<string, unknown>
  try { body = await request.json() } catch { return fail('invalid_request', 400, origin) }
  const db = createClient(url, key, { auth: { persistSession: false } })
  const resolvePartnerCode = async (value: string): Promise<string | null> => {
    const normalized = value.trim().toLowerCase()
    if (!privateLinkToken.test(normalized)) return normalizePartnerCode(normalized)
    const link = await db.from('booking_link_tokens').select('partner_id').eq('token', normalized).maybeSingle()
    if (link.error) throw link.error
    if (!link.data) return null
    const partner = await db.from('partner_academies').select('code').eq('id', link.data.partner_id).eq('active', true).maybeSingle()
    if (partner.error) throw partner.error
    return partner.data?.code ?? null
  }
  try {
    if (body.action === 'get-partner' && typeof body.code === 'string') {
      const resolvedCode = await resolvePartnerCode(body.code)
      if (!resolvedCode) return json(null, 200, origin)
      const { data, error } = await db.from('partner_academies').select('code,name,address,active,in_person_enabled,in_person_academy_id,in_person_location:in_person_academy_id(name,address,active,in_person_enabled)').eq('code', resolvedCode).eq('active', true).maybeSingle()
      if (error) throw error
      const location = data ? partnerLocation(data) : null
      if (data && privateLinkToken.test(body.code.trim().toLowerCase())) {
        return json({ code: body.code.trim().toLowerCase(), name: location?.name ?? 'Unidade de atendimento', address: location?.address ?? '', active: true, inPersonEnabled: Boolean(location), trimestralAmountCents: data.code === 'team-caetano' ? 20000 : 25000, showFridaySchedule: data.code === 'youfit-santissimo', ...(location ? { inPersonLocation: location } : {}) }, 200, origin)
      }
      return json(data ? { code: data.code, name: data.name, address: data.address, active: data.active, inPersonEnabled: Boolean(location), trimestralAmountCents: data.code === 'team-caetano' ? 20000 : 25000, ...(data.in_person_academy_id && location ? { inPersonLocation: location } : {}) } : null, 200, origin)
    }
    if (body.action === 'get-slots' && (body.mode === 'online' || body.mode === 'presencial')) {
      let academyId: string | null = null
      if (body.mode === 'presencial' && typeof body.academyCode === 'string') { const resolvedCode = await resolvePartnerCode(body.academyCode); if (!resolvedCode) return fail('partner_not_found', 404, origin); const partner = await db.from('partner_academies').select('id,in_person_enabled').eq('code', resolvedCode).eq('active', true).maybeSingle(); if (partner.error) throw partner.error; if (!partner.data) return fail('partner_not_found', 404, origin); if (!partner.data.in_person_enabled) return json([], 200, origin); academyId = partner.data.id }
      const { data, error } = await db.rpc('get_available_slots', { p_mode: body.mode, p_academy: academyId }); if (error) throw error
      return json((data ?? []).map((slot) => ({ id: slot.id, mode: slot.mode, startsAt: slot.starts_at, endsAt: slot.ends_at })), 200, origin)
    }
    if (body.action === 'reserve' && body.input && typeof body.input === 'object') {
      const input = body.input as Record<string, unknown>
      if (!['online','presencial'].includes(String(input.mode)) || typeof input.slotId !== 'string' || typeof input.name !== 'string' || typeof input.email !== 'string' || typeof input.phone !== 'string' || typeof input.birthDate !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(input.birthDate) || !Number.isInteger(input.age) || Number(input.age) < 1 || Number(input.age) > 120 || input.consentBooking !== true || input.consentSharing !== true) return fail('invalid_request', 400, origin)
      let referrerName: string | null
      try { referrerName = normalizeReferral(input.referrerName) } catch { return fail('invalid_request', 400, origin) }
      let academyId: string | null = null
      let originKind: 'partner' | 'direct' = 'direct'
      let location: { name: string; address: string } | null = null
      if (input.academyCode) {
        if (typeof input.academyCode !== 'string') return fail('invalid_request', 400, origin)
        const resolvedCode = await resolvePartnerCode(input.academyCode)
        if (!resolvedCode) return fail('partner_not_found', 404, origin)
        const partner = await db.from('partner_academies').select('id,name,address,in_person_enabled,in_person_academy_id,in_person_location:in_person_academy_id(name,address,active,in_person_enabled)').eq('code', resolvedCode).eq('active', true).maybeSingle()
        if (partner.error) throw partner.error
        if (!partner.data) return fail('partner_not_found', 404, origin)
        location = partnerLocation(partner.data)
        if (input.mode === 'presencial' && !location) return fail('partner_required', 400, origin)
        academyId = partner.data.id
        originKind = 'partner'
      }
      const { data, error } = await db.rpc('create_temporary_reservation', { p_slot: input.slotId, p_name: input.name.trim(), p_email: input.email.trim().toLowerCase(), p_phone: input.phone.replace(/\D/g,''), p_birth_date: input.birthDate, p_age: input.age, p_academy: academyId, p_referrer_name: referrerName, p_origin_kind: originKind, p_origin_partner: originKind === 'partner' ? academyId : null })
      if (error) { if (error.message.includes('slot_unavailable')) return fail('slot_unavailable', 409, origin); throw error }
      return json({ id: data.id, slotId: data.slot_id, mode: data.mode, status: data.status, expiresAt: data.expires_at, referrerName: data.referrer_name, unitName: data.mode === 'online' ? 'Zoom' : location?.name ?? null, unitAddress: data.mode === 'presencial' ? location?.address ?? null : null }, 201, origin)
    }
    if (body.action === 'get-payment-confirmation' && uuid.test(String(body.reservationId))) {
      const { data, error } = await db.from('reservations').select('status,mode,referrer_name,origin_kind,origin_name,patients(name,email,phone,birth_date,age),availability_slots(starts_at,partner_academies(name,address)),reservation_payments(plan_code)').eq('id', body.reservationId).maybeSingle()
      if (error) throw error
      if (!data || data.status !== 'confirmed') return json({ status: 'pending' }, 202, origin)
      const patient = data.patients as unknown as { name: string; email: string; phone: string; birth_date: string | null; age: number | null } | null
      const slot = data.availability_slots as unknown as { starts_at: string; partner_academies: { name: string; address: string } | null } | null
      const payment = data.reservation_payments as unknown as { plan_code: string }[] | null
      if (!patient || !slot) throw new Error('confirmation_payload_missing')
      const originLabel = data.origin_kind === 'partner' ? 'Origem da consulta: link de unidade' : data.origin_kind === 'direct' ? 'Origem da consulta: Agendamento direto — link do nutricionista' : 'Origem da consulta: Origem não identificada (reserva anterior sem origem registrada)'
      const message = paymentConfirmationMessage({ patient, startsAt: slot.starts_at, mode: data.mode, planCode: payment?.[0]?.plan_code, unitName: slot.partner_academies?.name, unitAddress: slot.partner_academies?.address, referrerName: data.referrer_name, originLabel })
      return json({ status: 'confirmed', whatsappUrl: `https://wa.me/${nutritionistWhatsApp()}?text=${encodeURIComponent(message)}` }, 200, origin)
    }
    return fail('invalid_request', 400, origin)
  } catch { console.error(JSON.stringify({ event: 'public_booking_error' })); return fail('service_unavailable', 503, origin) }
})
