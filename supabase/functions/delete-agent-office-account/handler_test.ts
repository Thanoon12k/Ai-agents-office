import {deleteAccount} from './handler.ts';
Deno.test('only verified caller can be deleted; no arbitrary IDs', async () => {
  const cfg = {url:'https://test.invalid', anon:'anon-fixture', admin:'admin-fixture'};
  const userId = '11111111-1111-4111-8111-111111111111';
  const calls: string[] = [];
  const transport = (async (input: string | URL | Request, init?: RequestInit) => {
    calls.push(String(input));
    if (String(input).endsWith('/auth/v1/user')) {
      if (new Headers(init?.headers).get('authorization') !== 'Bearer valid') return new Response('', {status:401});
      return Response.json({id: userId, role:'authenticated', is_anonymous:false});
    }
    if (String(input).endsWith('/auth/v1/admin/users/' + userId) &&
        init?.method === 'DELETE' &&
        new Headers(init?.headers).get('authorization') === 'Bearer admin-fixture')
      return Response.json({});
    throw Error('unexpected request');
  }) as typeof fetch;
  const call = (body: object, token = 'valid') => deleteAccount(new Request('https://function.invalid/', {
    method:'POST', headers:{authorization:'Bearer ' + token}, body:JSON.stringify(body),
  }), cfg, transport);
  if ((await call({confirm: true, id:'victim'})).status !== 400 || Number(calls.length) !== 0)
    throw Error('accepted arbitrary account ID');
  if ((await call({confirm: true}, 'invalid')).status !== 401 || Number(calls.length) !== 1)
    throw Error('invalid token caused delete');
  if ((await call({confirm:true})).status !== 200 ||
      calls[calls.length - 1] !== cfg.url + '/auth/v1/admin/users/' + userId)
    throw Error('verified caller not deleted');
});

Deno.test('external deletion preflight permits only configured publisher origin', async () => {
 const cfg = {url:'https://test.invalid',anon:'anon-fixture',admin:'admin-fixture',webOrigin:'https://app.example'};
 const request=(origin:string)=>deleteAccount(new Request('https://function.invalid',{method:'OPTIONS',headers:{origin}}),cfg);
 const allowed=await request('https://app.example');
 if(allowed.status!==204||allowed.headers.get('access-control-allow-origin')!=='https://app.example')throw Error('configured publisher CORS not supported');
 if((await request('https://other.example')).status!==403)throw Error('unapproved publisher accepted');
});
