// The first reserved QR belongs to YouFit; keep its existing academy and slots.
export function normalizePartnerCode(code: string): string {
  const normalized = code.trim().toLowerCase()
  if (normalized === '1') return 'parceiro-03'
  if (normalized === '2') return 'parceiro-04'
  return normalized === 'parceiro-01' ? 'youfit-santissimo' : normalized
}
