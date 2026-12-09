import { assertNativeEnabled,scheduleSchema } from '@/lib/server/native';
import { assertOrigin,databaseError,handle,json,parseBody } from '@/lib/server/http';
import { requireRh } from '@/lib/server/supabase';
export async function GET() {return handle(async()=>{assertNativeEnabled();const {client}=await requireRh();const {data,error}=await client.from('native_schedules').select('*').order('kind');databaseError(error);return json({schedules:data});});}
export async function PUT(request:Request) {return handle(async()=>{
  assertNativeEnabled();assertOrigin(request);const {client}=await requireRh();const input=await parseBody(request,scheduleSchema);
  const {data,error}=await client.from('native_schedules').upsert({kind:input.kind,cadence_months:input.cadenceMonths,anchor_month:input.anchorMonth,enabled:input.enabled},{onConflict:'kind'}).select().single();databaseError(error);return json({schedule:data});
});}
