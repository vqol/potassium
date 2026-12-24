// makes the small made-up export used by RaycastImportTests, the same way Raycast writes one
const c = require('crypto'), z = require('zlib')
const salt = c.randomBytes(16), iv = c.randomBytes(16)
const cipher = c.createCipheriv('aes-256-gcm', c.scryptSync('hunter2', salt, 32), iv)
const body = Buffer.concat([cipher.update(z.gzipSync(JSON.stringify({
  quicklinks: { quicklinks: [{ name: 'Search NPM', link: 'https://npmjs.com/search?q={argument name="q"}' }] },
  snippets: { snippets: [{ title: 'Sign off', keyword: '!so', text: 'thanks, {date}' }] },
  settings: { commands: [{ id: 'clipboard-history', extensionId: 'clipboard', alias: 'ch' }] },
}))), cipher.final(), cipher.getAuthTag()])
const head = z.gzipSync(JSON.stringify({ schemaVersion: 3, encryption: { iv: iv.toString('hex'), salt: salt.toString('hex') } }))
const len = Buffer.alloc(4); len.writeUInt32LE(head.length)
console.log(Buffer.concat([Buffer.from('RAYCFG3\n'), len, head, body]).toString('base64'))
