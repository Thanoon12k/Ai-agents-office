import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
const db = new PGlite();
const a = '00000000-0000-4000-8000-000000000001', b='00000000-0000-4000-8000-000000000002';
await db.exec(`
create role authenticated; create role anon;
create schema auth;
create table auth.users(id uuid primary key);
insert into auth.users values ('${a}'), ('${b}');
create function auth.uid() returns uuid language sql stable as $$
select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
create function auth.jwt() returns jsonb language sql stable as $$
select coalesce(nullif(current_setting('request.jwt.claims',true),'')::jsonb,'{}'::jsonb) $$;
grant usage on schema auth to authenticated, anon;
`);
await db.exec(await fs.readFile(new URL('../migrations/20261208152902_agent_office_tasks.sql', import.meta.url),'utf-8'));
const session=async (role,uid='',claims={})=>{
 await db.exec('RESET ROLE');
 await db.query("select set_config('request.jwt.claim.sub',$1,false), set_config('request.jwt.claims',$2,false)",[uid,JSON.stringify(claims)]);
 await db.exec('set role '+role);
};
const tbl='public.agent_office_tasks';
const payload=(id,status='queued')=>JSON.stringify({id,status,skill:'checklist',_processor_id:'device-1',text:'synthetic'});
const insert=(u,id)=>db.query('insert into '+tbl+' (user_id,id,payload) values ($1,$2,$3) returning updated_at',[u,id,payload(id)]);
await session('anon'); await assert.rejects(db.query('select * from '+tbl),{code:'42501'});
await session('authenticated',a,{is_anonymous:true});
assert.equal((await db.query('select * from '+tbl)).rows.length,0);
await assert.rejects(insert(a,'anon-row'),{code:'42501'});
await session('authenticated',a);
const first=(await db.query("insert into "+tbl+" (user_id,id,payload) values ($1,$2,$3) returning updated_at::text as rev",[a,'task-a',payload('task-a')])).rows[0].rev;
await assert.rejects(insert(b,'spoof'), {code:'42501'});
await session('authenticated',b);
assert.equal((await db.query('select * from '+tbl)).rows.length,0);
assert.equal((await db.query("update "+tbl+" set payload=$1 where id='task-a' returning id",[payload('task-a','done')])).rows.length,0);
await insert(b,'task-b');
await session('authenticated',a);
assert.deepEqual((await db.query('select id from '+tbl)).rows,[{id:'task-a'}]);
await assert.rejects(db.query("update "+tbl+" set user_id=$1 where id='task-a'",[b]),{code:'42501'});
const next=(await db.query("update "+tbl+" set payload=$1 where id='task-a' and updated_at=$2 returning updated_at::text as rev",[payload('task-a','done'),first])).rows[0].rev;
assert.notEqual(next,first);
assert.equal((await db.query("update "+tbl+" set payload=$1 where id='task-a' and updated_at=$2 returning id",[payload('task-a'),first])).rows.length,0);
const dead=(await db.query("update "+tbl+" set payload='{}', deleted_at='2000-01-01' where id='task-a' and updated_at=$1 returning deleted_at::text as deleted,updated_at::text as rev,payload",[next])).rows[0];
assert.deepEqual(dead.payload,{}); assert.equal(dead.deleted,dead.rev);
assert.equal((await db.query("update "+tbl+" set payload=$1,deleted_at=null where id='task-a' returning id",[payload('task-a')])).rows.length,0);
await assert.rejects(db.query("delete from "+tbl+" where id='task-a'"),{code:'42501'});
console.log('PASS: anonymous denial, cross-account isolation, ownership immutability, stale-write handling, scrubbed non-resurrectable tombstones.');
await db.close();
