import 'server-only';
import { createHash, randomBytes } from 'node:crypto';
import { createClient } from '@supabase/supabase-js';
import { cookies } from 'next/headers';
import { z } from 'zod';
import { ApiError, databaseError } from './http';
import { getSupabaseConfig, isDemoMode } from './supabase';

export const nativeCookie = 'cardio-native-session';
export const accessSchema = z.object({code:z.string().trim().regex(/^[a-f0-9]{64}$/i),captchaToken:z.string().max(4096).optional()}).strict();
export const submissionSchema = z.object({assignmentId:z.uuid(),scores:z.record(z.string().max(100),z.number().int().min(1).max(4)).refine(v=>Object.keys(v).length>0&&Object.keys(v).length<=100)}).strict();
export const scheduleSchema = z.object({kind:z.enum(['leadership','leader_to_employee','team','self']),cadenceMonths:z.union([z.literal(1),z.literal(2)]),anchorMonth:z.string().regex(/^20\d{2}-(0[1-9]|1[0-2])$/),enabled:z.boolean()}).strict();
export const issueCodeSchema = z.object({employeeId:z.uuid()}).strict();
export function assertNativeEnabled() {
  if (isDemoMode() || process.env.NATIVE_EVALUATIONS_ENABLED!=='true') throw new ApiError(503,'As avaliações nativas ainda não foram ativadas pelo RH.');
}
export function nativeCode() { const code=randomBytes(32).toString('hex'); return {code,hash:hashNativeCode(code)}; }
export function hashNativeCode(code:string) { return createHash('sha256').update(code.toLowerCase()).digest('hex'); }
export function nativeClient(token?:string) {
  const {url,key}=getSupabaseConfig();
  return createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false,detectSessionInUrl:false},...(token?{global:{headers:{Authorization:`Bearer ${token}`}}}:{})});
}
export async function nativeSession() {
  assertNativeEnabled();
  const token=(await cookies()).get(nativeCookie)?.value;
  if (!token) throw new ApiError(401,'Informe seu código individual de acesso.');
  const client=nativeClient(token);
  const {data:{user},error}=await client.auth.getUser(token);
  if(error||!user) throw new ApiError(401,'Sua sessão expirou. Solicite um novo código ao RH.');
  return client;
}
export function nativeRpcError(error:{code?:string}|null) {
  if(error?.code==='28000') throw new ApiError(401,'Sua sessão expirou. Solicite um novo código ao RH.');
  databaseError(error);
}
