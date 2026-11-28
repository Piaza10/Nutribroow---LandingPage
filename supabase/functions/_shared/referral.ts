export type ReferralFields = { referrerName?: string | null; referrerAcademy?: string | null }

export function normalizeReferral(value: unknown): string | null {
  if (value === undefined || value === null) return null
  if (typeof value !== 'string' || value.trim().length > 120) throw new Error('invalid_referral')
  return value.trim() || null
}

export const referralLines = (input: ReferralFields) => [
  `Indicado por: ${input.referrerName?.trim() || 'Não informado'}`,
  `Academia: ${input.referrerAcademy?.trim() || 'Não informado'}`,
]
