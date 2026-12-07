"use server";

import { redirect } from "next/navigation";
import { createClient } from "@/lib/supabase/server";
import { getSiteUrl } from "@/lib/site-url";
import { traduzirErroAuth } from "@/lib/supabase/auth-errors";
import {
  isDisplayNameValid,
  isUsernameFormatValid,
  normalizeDisplayName,
  normalizeUsername,
} from "@/lib/username";
import {
  PLATFORM_PURPOSES,
  SIGNUP_AGE_MESSAGES,
  acceptableDocuments,
  parseFormInt,
  signupAgeRefusal,
  todayParts,
} from "@/lib/platform/platform-core";

export type AuthActionState = { error: string | null; success?: boolean };

export async function login(_prevState: AuthActionState, formData: FormData): Promise<AuthActionState> {
  const email = String(formData.get("email") ?? "").trim();
  const password = String(formData.get("password") ?? "");

  if (!email || !password) {
    return { error: "Informe e-mail e senha." };
  }

  const supabase = await createClient();
  const { error } = await supabase.auth.signInWithPassword({ email, password });

  if (error) {
    return { error: traduzirErroAuth(error.message) };
  }

  redirect("/");
}

export async function signup(_prevState: AuthActionState, formData: FormData): Promise<AuthActionState> {
  const email = String(formData.get("email") ?? "").trim();
  const password = String(formData.get("password") ?? "");
  const username = normalizeUsername(String(formData.get("username") ?? ""));
  const displayName = normalizeDisplayName(String(formData.get("display_name") ?? ""));

  if (!email || !password) {
    return { error: "Informe e-mail e senha." };
  }
  if (password.length < 6) {
    return { error: "A senha precisa ter pelo menos 6 caracteres." };
  }
  // Mesmas regras aplicadas por handle_new_user() no banco (ver
  // database/schema/1020_create_handle_new_user_function.sql) — validação
  // aqui é só antecipação de UX, a autoridade final é o banco.
  if (!isUsernameFormatValid(username)) {
    return { error: "Nome de usuário inválido: use de 3 a 20 caracteres (letras minúsculas, números e _)." };
  }
  if (!isDisplayNameValid(displayName)) {
    return { error: "Informe um nome de exibição de até 60 caracteres." };
  }

  // Cadastro geral (5413): mês e ano de nascimento; cadastro a partir de 12 anos e, enquanto o vínculo
  // parental não existir, só adultos. O gatilho platform_record_signup() revalida tudo no banco.
  const birthYear = parseFormInt(formData.get("birth_year"));
  const birthMonth = parseFormInt(formData.get("birth_month"));
  const ageRefusal = signupAgeRefusal(birthYear, birthMonth, todayParts());
  if (ageRefusal) {
    return { error: SIGNUP_AGE_MESSAGES[ageRefusal] };
  }

  const supabase = await createClient();
  const siteUrl = await getSiteUrl();

  // Documentos gerais: com versões publicadas no banco, o aceite é obrigatório no próprio cadastro.
  // Publicado no banco mas sem texto aprovado no site = cadastro indisponível (nunca aceitar sem texto).
  const legal: Record<string, string> = {};
  const { data: published, error: publishedError } = await supabase.rpc("get_published_platform_documents");
  const publishedMap = !publishedError && published && typeof published === "object" ? (published as Record<string, string>) : {};
  if (Object.keys(publishedMap).length > 0) {
    const docs = acceptableDocuments(publishedMap);
    if (!docs) {
      return { error: "O cadastro está temporariamente indisponível. Tente novamente mais tarde." };
    }
    if (formData.get("accept_terms") !== "on" || formData.get("acknowledge_privacy") !== "on") {
      return { error: "Para criar a conta, aceite os Termos Gerais de Uso e confirme que leu a Política de privacidade." };
    }
    for (const d of docs) legal[d.purpose === PLATFORM_PURPOSES[0] ? "terms_version" : "privacy_version"] = d.version;
  }

  const { error } = await supabase.auth.signUp({
    email,
    password,
    options: {
      emailRedirectTo: `${siteUrl}/auth/callback`,
      // Nomes exatos esperados por handle_new_user(): raw_user_meta_data
      // ->>'username' e ->>'display_name' (ver Query 1020). birth_year/birth_month e as versões
      // aceitas: platform_record_signup() (5413).
      data: { username, display_name: displayName, birth_year: String(birthYear), birth_month: String(birthMonth), ...legal },
    },
  });

  if (error) {
    return { error: traduzirErroAuth(error.message) };
  }

  return { error: null, success: true };
}

export async function requestPasswordReset(
  _prevState: AuthActionState,
  formData: FormData,
): Promise<AuthActionState> {
  const email = String(formData.get("email") ?? "").trim();
  if (!email) {
    return { error: "Informe seu e-mail." };
  }

  const supabase = await createClient();
  const siteUrl = await getSiteUrl();

  // Nunca revela se o e-mail existe ou não (evita enumeração de contas) — sempre
  // reporta sucesso ao usuário, independente do resultado real da chamada.
  await supabase.auth.resetPasswordForEmail(email, {
    redirectTo: `${siteUrl}/auth/callback?next=/atualizar-senha`,
  });

  return { error: null, success: true };
}

export async function updatePassword(
  _prevState: AuthActionState,
  formData: FormData,
): Promise<AuthActionState> {
  const password = String(formData.get("password") ?? "");
  if (password.length < 6) {
    return { error: "A senha precisa ter pelo menos 6 caracteres." };
  }

  const supabase = await createClient();
  const { error } = await supabase.auth.updateUser({ password });

  if (error) {
    return { error: traduzirErroAuth(error.message) };
  }

  redirect("/");
}

export async function logout() {
  const supabase = await createClient();
  await supabase.auth.signOut();
  redirect("/login");
}
