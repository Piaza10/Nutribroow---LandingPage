import { normalizePartnerCode } from './partner-code.ts'

Deno.test('maps the first reserved QR to the existing YouFit academy', () => {
  if (normalizePartnerCode('parceiro-01') !== 'youfit-santissimo') throw new Error('missing YouFit QR alias')
})
Deno.test('normalizes QR casing and surrounding whitespace', () => {
  if (normalizePartnerCode(' PARCEIRO-01 ') !== 'youfit-santissimo') throw new Error('alias normalization failed')
})
Deno.test('preserves canonical and unrelated partner codes', () => {
  for (const code of ['youfit-santissimo','team-caetano','parceiro-02','parceiro-03','parceiro-08','unknown-code']) {
    if (normalizePartnerCode(code) !== code) throw new Error(`unexpected partner mapping: ${code}`)
  }
})
