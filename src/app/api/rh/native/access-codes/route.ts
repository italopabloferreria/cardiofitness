import { assertNativeEnabled,issueCodeSchema,nativeCode } from '@/lib/server/native';
import { assertOrigin,databaseError,handle,json,parseBody } from '@/lib/server/http';
import { requireRh } from '@/lib/server/supabase';
export async function POST(request:Request) { return handle(async()=>{
  assertNativeEnabled(); assertOrigin(request); const {client}=await requireRh(); const input=await parseBody(request,issueCodeSchema); const secret=nativeCode();
  const {data,error}=await client.rpc('native_issue_code',{p_employee:input.employeeId,p_hash:secret.hash}); databaseError(error);
  return json({code:secret.code,expiresAt:data,notice:'Código exibido uma única vez. Entregue individualmente ao colaborador.'});
}); }
