// Supabase 연결 정보. 웹과 로컬이 이 파일 하나를 함께 쓰고, GitHub에도 올라간다.
// 브라우저에 공개되도록 만든 두 값(Project URL, Publishable key)만 적는다.
// secret 키(sb_secret_...)나 service_role 키는 절대 넣지 말 것.
window.ENV = {
  SUPABASE_URL: "https://eqtnffzumtsafawmltdx.supabase.co",
  SUPABASE_ANON_KEY: "sb_publishable_4EHvyOQ45hK7cDxVJ78teA_L4nVbRSE",
};
