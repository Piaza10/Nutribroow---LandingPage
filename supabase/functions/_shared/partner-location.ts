type Location = { name: string; address: string; active: boolean; in_person_enabled: boolean }
export type PartnerLocationRow = {
  name: string
  address: string
  in_person_enabled: boolean
  in_person_academy_id?: string | null
  in_person_location?: Location | null
}

export function partnerLocation(partner: PartnerLocationRow): { name: string; address: string } | null {
  if (!partner.in_person_enabled) return null
  if (!partner.in_person_academy_id) return { name: partner.name, address: partner.address }
  const location = partner.in_person_location
  return location?.active && location.in_person_enabled ? { name: location.name, address: location.address } : null
}
