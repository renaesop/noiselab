// The App Store credential stays in the protected Actions environment. The
// public job log carries only a short report encrypted for this invocation.
import { execFileSync } from 'node:child_process'
import { createPublicKey, generateKeyPairSync, privateDecrypt, publicEncrypt, sign } from 'node:crypto'
import { pathToFileURL } from 'node:url'

const repo = 'renaesop/noiselab'
const app = '/v1/apps/6852619992'
const paths = [app + '/appStoreVersions', app + '/builds']
const encode = object => Buffer.from(JSON.stringify(object)).toString('base64url')

export async function report(env, get = fetch) {
  const key = createPublicKey({
    key: Buffer.from(env.REPLY_KEY, 'base64url'), type: 'spki', format: 'der'
  })
  if (key.asymmetricKeyType !== 'rsa' || key.asymmetricKeyDetails.modulusLength !== 4096)
    throw new Error('Invalid reply key')

  const now = Math.floor(Date.now() / 1000)
  const header = encode({ alg: 'ES256', kid: env.ASC_KEY_ID, typ: 'JWT' })
  const claims = encode({
    iss: env.ASC_ISSUER_ID, iat: now - 5, exp: now + 120, aud: 'appstoreconnect-v1',
    scope: paths.map(path => 'GET ' + path)
  })
  const body = header + '.' + claims
  const signature = sign('sha256', Buffer.from(body), {
    key: env.ASC_PRIVATE_KEY, dsaEncoding: 'ieee-p1363'
  }).toString('base64url')
  const [versions, builds] = await Promise.all(paths.map(async path => {
    const result = await get('https://api.appstoreconnect.apple.com' + path + '?limit=50', {
      method: 'GET', redirect: 'error', signal: AbortSignal.timeout(20000),
      headers: { Authorization: 'Bearer ' + body + '.' + signature }
    })
    if (!result.ok) throw new Error('Apple HTTP ' + result.status + ' on ' + path.split('/').pop())
    const json = await result.json()
    if (!Array.isArray(json.data)) throw new Error('Missing Apple response')
    return json.data.map(row => row.attributes)
  }))
  const latest = rows => rows.sort((a,b) => Date.parse(b.uploadedDate || b.createdDate)
    - Date.parse(a.uploadedDate || a.createdDate)).slice(0, 4)
  const summary = {
    versions: latest(versions.filter(v => v.platform === 'IOS')).map(v =>
      [v.versionString, v.appVersionState || v.appStoreState]),
    builds: latest(builds).map(b => [b.version, b.processingState, b.expired])
  }
  return publicEncrypt({key, oaepHash: 'sha256'}, Buffer.from(JSON.stringify(summary))).toString('base64url')
}

function checkStatus() {
  const { publicKey, privateKey } = generateKeyPairSync('rsa', { modulusLength: 4096 })
  const publicText = publicKey.export({format: 'der', type: 'spki'}).toString('base64url')
  const gh = (...args) => execFileSync('gh', [...args, '--repo', repo], { encoding: 'utf8' })
  const url = gh('workflow', 'run', 'app-store-status.yml', '--ref', 'main', '-f', 'reply_key=' + publicText).trim()
  const id = url.match(/\/actions\/runs\/(\d+)$/)?.[1]
  if (!id) throw new Error('Use a gh version that returns the workflow run URL')
  console.log(url)
  gh('run', 'watch', id, '--exit-status', '--interval', '5')
  const sealed = gh('run', 'view', id, '--log').match(/NoiseLab-report=([A-Za-z0-9_-]+)/)?.[1]
  if (!sealed) throw new Error('Missing protected status report')
  const data = privateDecrypt({key: privateKey, oaepHash: 'sha256'}, Buffer.from(sealed, 'base64url'))
  console.log(JSON.stringify(JSON.parse(data), null, 2))
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (process.argv[2] === '--report') {
    try { console.log('NoiseLab-report=' + await report(process.env)) }
    catch (error) {
      // Never pass response bodies or signing errors through to a public log.
      console.error(/^Apple HTTP \d+ on \w+$/.test(error.message) ? error.message : 'Status check failed')
      process.exitCode = 1
    }
  } else checkStatus()
}
