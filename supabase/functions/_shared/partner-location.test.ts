import { partnerLocation } from './partner-location.ts'

Deno.test('both store origins resolve the same physical consulting room', () => {
  const location = { name: 'Consultório Campo Grande', address: 'Rua Campo Grande, 1014, sala 526', active: true, in_person_enabled: true }
  for (const name of ['Labudega loja 1', 'Labudega loja 2']) {
    const result = partnerLocation({ name, address: '', in_person_enabled: true, in_person_academy_id: 'clinic', in_person_location: location })
    if (result?.name !== location.name || result.address !== location.address) throw new Error('store confused with physical location')
  }
})
Deno.test('a missing, inactive or disabled linked consulting room cannot be booked', () => {
  const partner = { name: 'Labudega loja 1', address: '', in_person_enabled: true, in_person_academy_id: 'clinic' }
  for (const in_person_location of [null, { name: 'Clinic', address: 'Address', active: false, in_person_enabled: true }, { name: 'Clinic', address: 'Address', active: true, in_person_enabled: false }]) {
    if (partnerLocation({ ...partner, in_person_location }) !== null) throw new Error('unavailable location exposed')
  }
})
Deno.test('academies keep their own location and disabled partners remain disabled', () => {
  const partner = { name: 'Academia YouFit Santíssimo', address: 'Estr. dos Sete Riachos, 50', in_person_enabled: true }
  if (partnerLocation(partner)?.name !== partner.name || partnerLocation(partner)?.address !== partner.address) throw new Error('own academy location changed')
  if (partnerLocation({ ...partner, in_person_enabled: false }) !== null) throw new Error('disabled origin exposed')
})
