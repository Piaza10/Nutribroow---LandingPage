import { referralLines, type ReferralFields } from '../_shared/referral.ts'
import { attendanceLines, type AttendanceFields } from '../_shared/attendance.ts'

type Input = ReferralFields & AttendanceFields & {
  patient: { name: string; email: string; phone: string; birth_date: string | null; age: number | null }
  startsAt: string
  mode: string
  originLabel: string
  planCode?: string
}

export function paymentConfirmationMessage(input: Input) {
  const patient = input.patient
  const appointment = new Intl.DateTimeFormat('pt-BR', { dateStyle: 'full', timeStyle: 'short', timeZone: 'America/Sao_Paulo' }).format(new Date(input.startsAt))
  return [
    `Olá! Meu nome é ${patient.name}.`, '', 'Acabei de confirmar minha consulta Nutri Broow.',
    `Plano: ${input.planCode === 'consulta_trimensal' ? 'Consulta Trimestral' : 'Consulta Mensal'}.`,
    `Data e horário: ${appointment}.`, `Modalidade: ${input.mode === 'online' ? 'Online' : 'Presencial'}.`,
    `E-mail: ${patient.email}.`, `Telefone: ${patient.phone}.`,
    patient.age ? `Idade: ${patient.age} anos.` : '',
    patient.birth_date ? `Data de nascimento: ${patient.birth_date.split('-').reverse().join('/')}.` : '',
    ...attendanceLines(input),
    input.originLabel,
    ...referralLines(input),
  ].filter(Boolean).join('\n')
}
