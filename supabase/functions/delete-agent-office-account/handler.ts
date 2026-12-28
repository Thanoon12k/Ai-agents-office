type Settings = { url: string; anon: string; admin: string };
const response = (code: number, payload: object) =>
  Response.json(payload, { status: code, headers: { 'cache-control': 'no-store' } });

export async function deleteAccount(
  req: Request, cfg: Settings, request: typeof fetch = fetch,
): Promise<Response> {
  if (req.method !== 'POST') return response(405, {error: 'method'});
  const auth = req.headers.get('authorization');
  if (!auth?.startsWith('Bearer ')) return response(401, {error: 'authentication'});
  const body = await req.json().catch(() => null);
  if (!body || body.confirm !== true || Object.keys(body).length !== 1)
    return response(400, {error: 'confirmation'});
  if (!cfg.url.startsWith('https://') || !cfg.anon || !cfg.admin)
    return response(503, {error: 'configuration'});
  try {
    // The Auth server checks the access token and returns the current user.
    const verified = await request(cfg.url + '/auth/v1/user', {
      headers: {authorization: auth, apikey: cfg.anon},
    });
    if (!verified.ok) return response(401, {error: 'authentication'});
    const user = await verified.json();
    if (user.role !== 'authenticated' || user.is_anonymous === true ||
        typeof user.id !== 'string' || !/^[0-9a-f-]{36}$/i.test(user.id))
      return response(403, {error: 'account'});
    // No client-provided user ID: hard-delete exactly the verified caller.
    // Foreign-key ON DELETE CASCADE clears their task rows and tombstones.
    const removed = await request(cfg.url + '/auth/v1/admin/users/' + user.id, {
      method: 'DELETE',
      headers: {authorization: 'Bearer ' + cfg.admin, apikey: cfg.admin},
    });
    if (!removed.ok) return response(502, {error: 'not_confirmed'});
    return response(200, {deleted: true});
  } catch {
    return response(502, {error: 'not_confirmed'});
  }
}
