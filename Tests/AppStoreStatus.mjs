import assert from 'node:assert/strict'
import { generateKeyPairSync, privateDecrypt, verify } from 'node:crypto'
import { report } from '../Scripts/app-store-status.mjs'

const signing = generateKeyPairSync('ec', { namedCurve: 'P-256' })
const receiver = generateKeyPairSync('rsa', { modulusLength: 4096 })
const env = {
  ASC_PRIVATE_KEY: signing.privateKey.export({format: 'pem', type: 'pkcs8'}),
  ASC_KEY_ID: 'KEY', ASC_ISSUER_ID: 'ISSUER',
  REPLY_KEY: receiver.publicKey.export({format: 'der', type: 'spki'}).toString('base64url')
}
const paths = ['/v1/apps/6852619992/appStoreVersions', '/v1/apps/6852619992/builds']
const fixtures = [
  [{ platform: 'IOS', versionString: '1.0', appStoreState: 'WAITING_FOR_REVIEW' },
   { platform: 'MAC_OS', versionString: '9', appStoreState: 'REJECTED' }],
  [{ version: '3', processingState: 'VALID', expired: false, uploadedDate: '2026-03-01' },
   { version: '5', processingState: 'PROCESSING', expired: false, uploadedDate: '2026-03-06' }]
]
const calls = []
const sealed = await report(env, async (url, options) => {
  const index = calls.length
  calls.push(url)
  assert.equal(url, 'https://api.appstoreconnect.apple.com' + paths[index] + '?limit=50')
  assert.equal(options.method, 'GET')
  assert.equal(options.redirect, 'error')
  const [header, body, sig] = options.headers.Authorization.slice(7).split('.')
  const claims = JSON.parse(Buffer.from(body,'base64url'))
  assert.deepEqual(claims.scope, paths.map(p => 'GET ' + p))
  assert.ok(claims.exp - claims.iat <= 125)
  assert.ok(verify('sha256', Buffer.from(header + '.' + body),
    {key: signing.publicKey, dsaEncoding: 'ieee-p1363'}, Buffer.from(sig, 'base64url')))
  return {ok:true, json: () => ({ data: fixtures[index].map(row =>
    ({attributes: {...row, privateNote: 'omit'}})) })}
})
assert.equal(calls.length, 2)
const summary = privateDecrypt({key:receiver.privateKey, oaepHash:'sha256'}, Buffer.from(sealed,'base64url'))
assert.deepEqual(JSON.parse(summary), {
  versions: [['1.0','WAITING_FOR_REVIEW']],
  builds: [['5','PROCESSING',false],['3','VALID',false]]
})
await assert.rejects(report(env, async () => ({ok:false, status:403})), /Apple HTTP 403/)
console.log('PASS read-only scope, signed requests, limited response, private delivery and error handling')
