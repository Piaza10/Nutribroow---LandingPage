import { mkdir, readFile, writeFile } from 'node:fs/promises'
import { createRequire } from 'node:module'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const output = path.resolve(process.argv[2] ?? '')
const relative = path.relative(root, output)
if (!process.argv[2] || (!relative.startsWith(`..${path.sep}`) && relative !== '..' && !path.isAbsolute(relative))) {
  throw new Error('Informe uma pasta privada fora do repositório.')
}
const require = createRequire(path.join(root, 'frontend/package.json'))
const QRCode = require('qrcode')
const rows = JSON.parse((await readFile(path.join(output, 'links.json'), 'utf8')).replace(/^\uFEFF/, ''))
if (!Array.isArray(rows) || rows.length !== 9 || new Set(rows.map(row => row.template)).size !== 9 ||
  rows.some(row => !/^0[1-9]$/.test(row.template) || !/^[0-9a-f]{32}-[0-9]{1,2}$/.test(row.token))) {
  throw new Error('A lista privada de unidades está incompleta ou inválida.')
}
const escapeXml = value => value.replace(/[&<>"']/g, char => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&apos;' })[char])
const logo = (await readFile(path.join(root, 'frontend/src/assets/nutri-broow-logo-transparent.png'))).toString('base64')
await mkdir(path.join(output, 'qr'), { recursive: true })
await mkdir(path.join(output, 'cartazes'), { recursive: true })
const csv = ['Unidade;Nome;Link']
for (const row of rows) {
  const label = row.token.split('-').at(-1)
  const url = `https://nutribroow.com/?u=${row.token}`
  const base = path.join(output, 'qr', `unidade-${label}`)
  const options = { width: 1024, margin: 4, color: { dark: '#000000', light: '#ffffff' } }
  const png = await QRCode.toBuffer(url, { ...options, type: 'png' })
  await writeFile(`${base}.png`, png)
  await writeFile(`${base}.svg`, await QRCode.toString(url, { ...options, type: 'svg' }))
  const template = row.template === '09' ? '05' : row.template
  let poster = await readFile(path.join(root, `print/posters/parceiro-${template}-cartaz.svg`), 'utf8')
  if (row.template === '09') poster = poster.replaceAll('Academia Corpo Perfeito Vista Alegre', escapeXml(row.name)).replaceAll('Unidade 05', 'Unidade 09')
  poster = poster.replace(/href="\.\.\/qr\/parceiro-\d+\.svg"/, `href="data:image/png;base64,${png.toString('base64')}"`)
    .replace(/href="\.\.\/\.\.\/frontend\/src\/assets\/nutri-broow-logo-transparent\.png"/, `href="data:image/png;base64,${logo}"`)
  await writeFile(path.join(output, 'cartazes', `unidade-${label}.svg`), poster)
  csv.push([label, row.name, url].map(value => `"${String(value).replaceAll('"', '""')}"`).join(';'))
}
await writeFile(path.join(output, 'links.csv'), `\uFEFF${csv.join('\r\n')}\r\n`)
console.log(`Gerados ${rows.length} QR codes e cartazes na pasta privada.`)
