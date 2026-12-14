// The first reserved QR belongs to YouFit; keep its existing academy and slots.
export function normalizePartnerCode(code: string): string {
  const normalized = code.trim().toLowerCase()
  const unitAliases: Record<string, string> = {
    '1': 'parceiro-03',
    '2': 'parceiro-04',
    'unidade-01': 'youfit-santissimo',
    'unidade-02': 'parceiro-02',
    'unidade-03': 'parceiro-03',
    'unidade-04': 'parceiro-04',
    'unidade-05': 'parceiro-05',
    'unidade-06': 'parceiro-06',
    'unidade-07': 'parceiro-07',
    'unidade-08': 'parceiro-08',
    'unidade-09': 'parceiro-09',
  }
  const alias = unitAliases[normalized]
  if (alias) return alias
  return normalized === 'parceiro-01' ? 'youfit-santissimo' : normalized
}
