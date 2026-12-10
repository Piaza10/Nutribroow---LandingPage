export type ReferralFields = { referrerName?: string | null }

export function normalizeReferral(value: unknown): string | null {
  if (value === undefined || value === null) return null
  if (typeof value !== 'string' || value.trim().length > 120) throw new Error('invalid_referral')
  return value.trim() || null
}

export const referralLines = (input: ReferralFields) => [
  `Encaminhado por: ${input.referrerName?.trim() || 'Não informado'}`,
]
