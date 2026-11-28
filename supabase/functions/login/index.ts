// 아이디·비밀번호로 로그인하고, 성공할 때마다 login_logs에 접속 시간을 남기는 Supabase Edge Function
//
// 배포 방법 (둘 중 하나)
// 1) 대시보드: Edge Functions → Deploy a new function → Via Editor → 이름 login → 이 파일 내용 붙여넣기 → Deploy
//    배포 후 함수 설정에서 Verify JWT(Enforce JWT Verification)를 끈다.
// 2) 터미널: npx supabase functions deploy login --no-verify-jwt
//
// 로그인 전 방문자가 부르는 함수라 JWT 검증을 꺼야 한다.
// SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY는 Supabase가 자동으로 넣어준다.

import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

const url = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const noSession = { auth: { persistSession: false, autoRefreshToken: false } };
const admin = createClient(url, serviceKey, noSession);

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const { username, password } = await req.json().catch(() => ({}));
  if (typeof username !== "string" || typeof password !== "string" || !username || !password) {
    return json({ error: "invalid_request" }, 400);
  }

  const { data: email, error: lookupError } = await admin.rpc("email_for_username", { _username: username });
  if (lookupError) {
    console.error("email lookup failed", lookupError);
    return json({ error: "server_error" }, 500);
  }
  // 없는 아이디도 틀린 비밀번호와 같은 응답: 어떤 아이디가 있는지 드러내지 않는다
  if (!email) return json({ error: "invalid_credentials" }, 401);

  // 로그인은 요청마다 새 클라이언트로: admin으로 하면 이후 DB 요청이 회원 권한으로 나가 기록이 막힌다
  const signer = createClient(url, serviceKey, noSession);
  const { data, error } = await signer.auth.signInWithPassword({ email, password });
  if (error) {
    if (error.code === "invalid_credentials") return json({ error: "invalid_credentials" }, 401);
    if (error.code === "email_not_confirmed") return json({ error: "email_not_confirmed" }, 403);
    console.error("sign in failed", error);
    return json({ error: "server_error" }, 500);
  }

  // 접속 시간은 DB가 now()로 정한다. 기록이 안 되면 로그인도 실패로 처리한다(접속 기록은 필수)
  const { error: logError } = await admin.from("login_logs").insert({ user_id: data.user.id });
  if (logError) {
    console.error("login log failed", logError);
    return json({ error: "server_error" }, 500);
  }

  return json({ access_token: data.session.access_token, refresh_token: data.session.refresh_token });
});
