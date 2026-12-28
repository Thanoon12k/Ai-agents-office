type Settings = { url: string; anon: string; admin: string; webOrigin?: string };
const response = (code: number, payload: object) =>
  Response.json(payload, { status: code, headers: { 'cache-control': 'no-store' } });

export async function deleteAccount(
  req: Request, cfg: Settings, request: typeof fetch = fetch,
): Promise<Response> {
  const origin = req.headers.get('origin');
  if (origin && origin !== cfg.webOrigin) return response(403, {error: 'origin'});
  const respond = (code: number, payload: object) => {
    const res = response(code, payload);
    if (origin) {res.headers.set('access-control-allow-origin',origin);res.headers.set('vary','Origin');}
    return res;
  };
  if (req.method === 'OPTIONS' && origin) {
    return new Response(null,{status:204,headers:{
      'access-control-allow-origin':origin,'vary':'Origin',
      'access-control-allow-methods':'POST, OPTIONS',
      'access-control-allow-headers':'authorization, apikey, content-type',
      'cache-control':'no-store',
    }});
  }
  if (req.method !== 'POST') return respond(405, {error: 'method'});
  const auth = req.headers.get('authorization');
  if (!auth?.startsWith('Bearer ')) return respond(401, {error: 'authentication'});
  const body = await req.json().catch(() => null);
  if (!body || body.confirm !== true || Object.keys(body).length !== 1)
    return respond(400, {error: 'confirmation'});
  if (!cfg.url.startsWith('https://') || !cfg.anon || !cfg.admin)
    return respond(503, {error: 'configuration'});
  try {
    // The Auth server checks the access token and returns the current user.
    const verified = await request(cfg.url + '/auth/v1/user', {
      headers: {authorization: auth, apikey: cfg.anon},
    });
    if (!verified.ok) return respond(401, {error: 'authentication'});
    const user = await verified.json();
    if (user.role !== 'authenticated' || user.is_anonymous === true ||
        typeof user.id !== 'string' || !/^[0-9a-f-]{36}$/i.test(user.id))
      return respond(403, {error: 'account'});
    // No client-provided user ID: hard-delete exactly the verified caller.
    // Foreign-key ON DELETE CASCADE clears their task rows and tombstones.
    const removed = await request(cfg.url + '/auth/v1/admin/users/' + user.id, {
      method: 'DELETE',
      headers: {authorization: 'Bearer ' + cfg.admin, apikey: cfg.admin},
    });
    if (!removed.ok) return respond(502, {error: 'not_confirmed'});
    return respond(200, {deleted: true});
  } catch {
    return respond(502, {error: 'not_confirmed'});
  }
}
