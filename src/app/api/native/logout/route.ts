import { cookies } from 'next/headers';
import { nativeCookie,nativeRpcError,nativeSession } from '@/lib/server/native';
import { assertOrigin,handle,json } from '@/lib/server/http';
export async function POST(request:Request) { return handle(async()=>{
  assertOrigin(request); const client=await nativeSession(); const {error}=await client.rpc('native_revoke_session'); nativeRpcError(error);
  (await cookies()).set(nativeCookie,'',{httpOnly:true,secure:process.env.NODE_ENV==='production',sameSite:'strict',path:'/api/native',maxAge:0}); return json({ok:true});
}); }
