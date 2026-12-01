import { sendConfirmationEmail } from '../_shared/resend.ts'

type ConfirmationPayload = {
  notification_id: string
  reservation_id: string
  patient_name: string
  patient_email: string
  patient_phone: string | null
  patient_birth_date: string | null
  patient_age: number | null
  plan_code: string | null
  mode: string
  referrer_name?: string | null
  referrer_academy?: string | null
  unit_name: string
  unit_address?: string | null
  starts_at: string
  ends_at: string
}

type Database = {
  rpc: (name: string, args: Record<string, unknown>) => Promise<{ data: ConfirmationPayload[] | null; error: { message: string } | null }>
}

type EmailSender = (input: {
  reservationId: string
  email: string
  patientName: string
  phone: string | null
  birthDate: string | null
  age: number | null
  planCode: string
  mode: string
  referrerName?: string | null
  referrerAcademy?: string | null
  unitName: string
  unitAddress?: string | null
  startsAt: string
  endsAt: string
}) => Promise<{ id: string }>

export async function processConfirmationEmail(db: Database, reservationId: string, send: EmailSender = sendConfirmationEmail): Promise<'sent' | 'skipped' | 'failed'> {
  const claimed = await db.rpc('claim_confirmation_email_payload', { p_reservation: reservationId })
  if (claimed.error) throw new Error('confirmation_email_payload')
  const notification = claimed.data?.[0]
  if (!notification) return 'skipped'

  try {
    if (!notification.plan_code) throw new Error('missing_reservation_payment')
    const sent = await send({
      reservationId: notification.reservation_id,
      email: notification.patient_email,
      patientName: notification.patient_name,
      phone: notification.patient_phone,
      birthDate: notification.patient_birth_date,
      age: notification.patient_age,
      planCode: notification.plan_code,
      mode: notification.mode,
      unitName: notification.unit_name,
      unitAddress: notification.unit_address ?? null,
      referrerName: notification.referrer_name ?? null,
      referrerAcademy: notification.referrer_academy ?? null,
      startsAt: notification.starts_at,
      endsAt: notification.ends_at,
    })
    const completed = await db.rpc('complete_confirmation_email', {
      p_notification: notification.notification_id,
      p_provider_id: sent.id,
      p_error: null,
    })
    if (completed.error) throw new Error('confirmation_email_completion')
    return 'sent'
  } catch (error) {
    const code = error instanceof Error ? error.message : 'resend_unknown'
    const completed = await db.rpc('complete_confirmation_email', {
      p_notification: notification.notification_id,
      p_provider_id: null,
      p_error: code,
    })
    if (completed.error) throw new Error('confirmation_email_completion')
    console.error('confirmation_email_failed', code)
    return 'failed'
  }
}
