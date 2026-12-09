import { assertNativeEnabled } from '@/lib/server/native';
import { handle,json } from '@/lib/server/http';
import { requireRh } from '@/lib/server/supabase';
import { readAll } from '@/lib/server/data';
export async function GET() {return handle(async()=>{
  assertNativeEnabled();const {client}=await requireRh();
  const [campaigns,assignments,submissions]=await Promise.all(['native_campaigns','native_assignments','native_submissions'].map(table=>readAll(client,table)));
  return json({campaigns,assignments,submissions});
});}
