// The first reserved QR belongs to YouFit; keep its existing academy and slots.
export function normalizePartnerCode(code: string): string {
  const normalized = code.trim().toLowerCase()
  return normalized === 'parceiro-01' ? 'youfit-santissimo' : normalized
}
