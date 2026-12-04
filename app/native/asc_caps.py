# Make sure the App IDs + capabilities exist (HealthKit, Push) using the App Store Connect API key.
import os, time, json, urllib.request, urllib.error, jwt
kid, iss = os.environ['ASC_KEY_ID'], os.environ['ASC_ISSUER_ID']
key = open(os.environ['KEYFILE']).read()
tok = jwt.encode({'iss': iss, 'iat': int(time.time()), 'exp': int(time.time()) + 900, 'aud': 'appstoreconnect-v1'}, key, algorithm='ES256', headers={'kid': kid, 'typ': 'JWT'})
def api(method, path, body=None):
    r = urllib.request.Request('https://api.appstoreconnect.apple.com' + path, method=method,
        data=json.dumps(body).encode() if body else None, headers={'Authorization': 'Bearer ' + tok, 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(r) as f: return f.status, json.loads(f.read() or b'{}')
    except urllib.error.HTTPError as e: return e.code, json.loads(e.read() or b'{}')
def bid(ident, name):
    s, j = api('GET', '/v1/bundleIds?filter[identifier]=' + ident + '&limit=5')
    for d in j.get('data', []):
        if d['attributes']['identifier'] == ident: return d['id']
    s, j = api('POST', '/v1/bundleIds', {'data': {'type': 'bundleIds', 'attributes': {'identifier': ident, 'name': name, 'platform': 'IOS'}}})
    print('create', ident, s); return j.get('data', {}).get('id')
app = bid('com.mesharimax78.azm', 'Azm')
wid = bid('com.mesharimax78.azm.RestWidget', 'Azm Rest Widget')
s, j = api('GET', f'/v1/bundleIds/{app}/bundleIdCapabilities')
have = {d['attributes']['capabilityType'] for d in j.get('data', [])}
print('caps:', sorted(have))
def enable(bid_, cap):
    s, j = api('POST', '/v1/bundleIdCapabilities', {'data': {'type': 'bundleIdCapabilities', 'attributes': {'capabilityType': cap},
        'relationships': {'bundleId': {'data': {'type': 'bundleIds', 'id': bid_}}}}})
    print('enable', cap, s, (j.get('errors') or [{}])[0].get('detail', ''))
# App Groups is not used (widget data goes through a shared keychain group) — remove it if an earlier run enabled it
for b_ in [app, wid]:
    if not b_: continue
    s, j = api('GET', f'/v1/bundleIds/{b_}/bundleIdCapabilities')
    for d in j.get('data', []):
        if d['attributes']['capabilityType'] == 'APP_GROUPS':
            s2, _ = api('DELETE', '/v1/bundleIdCapabilities/' + d['id']); print('disable APP_GROUPS', s2)
for cap in ['HEALTHKIT', 'PUSH_NOTIFICATIONS']:
    if cap not in have:
        s, j = api('POST', '/v1/bundleIdCapabilities', {'data': {'type': 'bundleIdCapabilities', 'attributes': {'capabilityType': cap},
            'relationships': {'bundleId': {'data': {'type': 'bundleIds', 'id': app}}}}})
        print('enable', cap, s, (j.get('errors') or [{}])[0].get('detail', ''))
