import { normalizeReferral, referralLines } from './referral.ts'
import { paymentConfirmationMessage } from '../public-booking/payment-confirmation.ts'

Deno.test('accepts omitted and independent referral fields, trimming values', () => {
  for (const value of [undefined, null, '', '   ']) if (normalizeReferral(value) !== null) throw new Error('expected absent referral')
  if (normalizeReferral(' João ') !== 'João') throw new Error('expected trimmed referral')
  if (normalizeReferral('x'.repeat(120))?.length !== 120) throw new Error('expected maximum length accepted')
  if (referralLines({referrerName: 'João'}).join('\n') !== 'Encaminhado por: João') throw new Error('expected optional referrer line')
})

Deno.test('rejects invalid types and excessive referral length', () => {
  for (const value of [0, true, {}, [], 'x'.repeat(121)]) {
    let rejected = false
    try { normalizeReferral(value) } catch { rejected = true }
    if (!rejected) throw new Error('expected invalid referral rejected')
  }
})

Deno.test('post-payment WhatsApp includes referral and round-trips special characters', () => {
  const input = { patient: {name: 'Ana Silva', email: 'ana@example.com', phone: '21999999999', birth_date: '1998-05-12', age: 28}, mode: 'online', startsAt: '2026-12-04T10:00:00Z', planCode: 'consulta_mensal', originLabel: 'Origem da consulta: Labudega loja 1', referrerName: 'João & José' }
  const message = paymentConfirmationMessage(input)
  const url = new URL(`https://wa.me/5521980966678?text=${encodeURIComponent(message)}`)
  const decoded = url.searchParams.get('text')!
  if (!decoded.includes('Origem da consulta: Labudega loja 1') || !decoded.includes('Encaminhado por: João & José') || decoded.includes('Academia:')) throw new Error('missing origin or optional referrer in post-payment WhatsApp')
  if (!decoded.includes('Plataforma: Zoom') || decoded.includes('Endereço:')) throw new Error('expected Zoom without physical address')
  if (!decoded.includes('sexta-feira, 4 de dezembro de 2026 às 07:00')) throw new Error('incorrect appointment time')
  const absent = paymentConfirmationMessage({...input, referrerName: undefined})
  if (!absent.includes('Encaminhado por: Não informado') || absent.includes('Academia:')) throw new Error('missing absent referrer fallback')
})
