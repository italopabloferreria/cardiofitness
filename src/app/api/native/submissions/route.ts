import { nativeSession,nativeRpcError,submissionSchema } from '@/lib/server/native';
import { assertOrigin,handle,json,parseBody } from '@/lib/server/http';
export async function POST(request:Request) { return handle(async()=>{
  assertOrigin(request); const client=await nativeSession(); const input=await parseBody(request,submissionSchema);
  const {data,error}=await client.rpc('native_submit',{p_assignment:input.assignmentId,p_scores:input.scores}); nativeRpcError(error);
  return json({submission:data});
}); }
