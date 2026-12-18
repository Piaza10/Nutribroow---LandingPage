import { describe, expect, it } from 'vitest'
import { resolvePlan } from './catalog'

describe('resolvePlan', () => {
  it('applies Team Caetano discount only to the trimestral plan', () => {
    expect(resolvePlan('consulta_trimensal', 'team-caetano')).toMatchObject({
      code: 'consulta_trimensal',
      unitAmountCents: 20_000,
      title: 'Plano Consulta Trimensal',
      discountOrigin: 'team-caetano',
    })
  })

  it('keeps the regular monthly price for a partner URL', () => {
    expect(resolvePlan('consulta_mensal', 'team-caetano').unitAmountCents).toBe(10_000)
  })

  it('uses the server price for an opaque link without identifying the unit', () => {
    expect(resolvePlan('consulta_trimensal', '0123456789abcdef0123456789abcdef-01', 20_000)).toMatchObject({
      title: 'Plano Consulta Trimensal', unitAmountCents: 20_000,
    })
    expect(resolvePlan('consulta_trimensal', 'team-caetano', 25_000).unitAmountCents).toBe(25_000)
  })
})
