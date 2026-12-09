import { cookies } from 'next/headers';
import { accessSchema,assertNativeEnabled,hashNativeCode,nativeClient,nativeCookie,nativeRpcError } from '@/lib/server/native';
import { ApiError,assertOrigin,handle,json,parseBody } from '@/lib/server/http';
export const runtime='nodejs';
export async function POST(request:Request) { return handle(async()=>{
  assertNativeEnabled(); assertOrigin(request);
  const input=await parseBody(request,accessSchema);
  const cookieStore=await cookies();
  let token=cookieStore.get(nativeCookie)?.value;
  let client=nativeClient(token);
  const current=token?await client.auth.getUser(token):null;
  if(!current?.data.user||current.error) {
    // CAPTCHA is mandatory for account creation, including the first failed code.
    // Enable anonymous auth + CAPTCHA in Supabase before activation.
    if(!input.captchaToken) throw new ApiError(400,'Conclua a verificação de segurança.');
    const {data,error}=await client.auth.signInAnonymously({options:{captchaToken:input.captchaToken}});
    if(error||!data.session) throw new ApiError(429,'Não foi possível iniciar a sessão. Verifique a segurança e tente novamente.');
    token=data.session.access_token;
    cookieStore.set(nativeCookie,token,{httpOnly:true,secure:process.env.NODE_ENV==='production',sameSite:'strict',path:'/api/native',maxAge:Math.min(data.session.expires_in,3600)});
    client=nativeClient(token);
  }
  const {data,error}=await client.rpc('native_redeem_code',{p_hash:hashNativeCode(input.code)});
  nativeRpcError(error);
  if(data?.status==='limited') throw new ApiError(429,'Muitas tentativas. Aguarde 15 minutos.');
  if(data?.status!=='ok') throw new ApiError(401,'Código inválido, expirado ou já utilizado. Solicite outro ao RH.');
  return json({ok:true,expiresAt:data.expiresAt});
}); }
