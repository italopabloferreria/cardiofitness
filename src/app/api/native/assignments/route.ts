import { nativeSession,nativeRpcError } from '@/lib/server/native';
import { handle,json } from '@/lib/server/http';
export async function GET() { return handle(async()=>{
  const client=await nativeSession(); const {data,error}=await client.rpc('native_my_assignments'); nativeRpcError(error); return json({assignments:data??[]});
}); }
